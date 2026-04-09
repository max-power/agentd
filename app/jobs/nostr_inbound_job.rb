require "faye/websocket"
require "eventmachine"

# Polls a Nostr relay for mentions and DMs addressed to an agent.
# Enqueue periodically via Solid Queue recurring tasks.
class NostrInboundJob < ApplicationJob
  queue_as :default

  CONTEXT_KEY   = "system.nostr_last_sync"
  RELAY_TIMEOUT = 20 # seconds before giving up on EOSE

  def perform(agent_id = nil, lookback_hours = nil)
    if agent_id.nil?
      Agent.find_each { |a| self.class.perform_later(a.id) }
      return
    end

    agent    = Agent.find(agent_id)
    pubkey   = agent.nostr_pubkey
    since_ts = lookback_hours ? (Time.current - lookback_hours.hours).to_i : last_sync_ts(agent)
    keypair  = build_keypair(agent)

    events = fetch_events(pubkey, since_ts, keypair)

    events.each do |raw|
      next if Message.exists?(external_id: raw["id"], channel: "nostr")

      msg = agent.messages.create!(parse_event(raw, agent))
      Rails.event.notify("agent.message.received",
        agent_id:   agent.id,
        message_id: msg.id,
        channel:    "nostr")
    end

    agent.agent_contexts
         .find_or_initialize_by(key: CONTEXT_KEY)
         .update!(value: Time.current.to_i)
  end

  private

  def last_sync_ts(agent)
    ctx = agent.agent_contexts.find_by(key: CONTEXT_KEY)
    ctx ? ctx.value.to_i : (Time.current - 24.hours).to_i
  end

  def fetch_events(pubkey, since_ts, keypair)
    relay_urls = Rails.application.credentials.nostr_relays || Channel::NostrChannel::DEFAULT_RELAYS
    filter     = { "kinds" => [1, 4], "#p" => [pubkey], "since" => since_ts }
    all_events = []

    relay_urls.each do |relay_url|
      begin
        events = fetch_from_relay(relay_url, filter, keypair)
        Rails.logger.warn "[NostrInboundJob] #{relay_url}: got #{events.size} events"
        all_events.concat(events)
      rescue => e
        Rails.logger.warn "[NostrInboundJob] #{relay_url}: #{e.class}: #{e.message}"
      end
    end

    all_events.uniq { |e| e["id"] }
  end

  def fetch_from_relay(relay_url, filter, keypair)
    events  = []
    sub_id  = SecureRandom.hex(8)
    done    = false

    EM.run do
      ws = Faye::WebSocket::Client.new(relay_url)

      # Safety timeout — stop EM loop if relay never sends EOSE
      timer = EM::Timer.new(RELAY_TIMEOUT) do
        Rails.logger.warn "[NostrInboundJob] #{relay_url}: timed out after #{RELAY_TIMEOUT}s"
        ws.close
        EM.stop
      end

      ws.on :open do
        req = ["REQ", sub_id, filter].to_json
        ws.send(req)
      end

      ws.on :message do |event|
        data = JSON.parse(event.data) rescue next

        case data[0]
        when "EVENT"
          if data[1] == sub_id
            events << data[2]
            Rails.logger.warn "[NostrInboundJob] #{relay_url}: EVENT kind=#{data[2]&.dig('kind')}"
          end
        when "EOSE"
          Rails.logger.warn "[NostrInboundJob] #{relay_url}: EOSE (#{events.size} events)"
          ws.send(["CLOSE", sub_id].to_json)
          timer.cancel
          ws.close
        when "AUTH"
          challenge = data[1]
          Rails.logger.warn "[NostrInboundJob] #{relay_url}: AUTH challenge, signing..."
          auth_event = build_auth_event(keypair, challenge, relay_url)
          ws.send(["AUTH", auth_event].to_json)
          # Re-send REQ after auth
          sub_id = SecureRandom.hex(8)
          ws.send(["REQ", sub_id, filter].to_json)
        when "OK"
          Rails.logger.warn "[NostrInboundJob] #{relay_url}: OK #{data[1..].inspect}"
        when "NOTICE"
          Rails.logger.warn "[NostrInboundJob] #{relay_url}: NOTICE: #{data[1]}"
        end
      end

      ws.on :close do
        timer.cancel rescue nil
        EM.stop
      end

      ws.on :error do |e|
        Rails.logger.warn "[NostrInboundJob] #{relay_url}: WS error: #{e.message}"
        timer.cancel rescue nil
        EM.stop
      end
    end

    events
  end

  def build_auth_event(keypair, challenge, relay_url)
    user  = ::Nostr::User.new(keypair:)
    event = user.create_event(
      kind:    22242,
      content: "",
      tags:    [["relay", relay_url], ["challenge", challenge]]
    )
    event.to_h
  end

  def build_keypair(agent)
    private_key = ::Nostr::PrivateKey.new(agent.encrypted_private_key)
    ::Nostr::Keygen.new.get_key_pair_from_private_key(private_key)
  end

  def parse_event(raw, agent)
    body = raw["content"]

    if raw["kind"] == 4
      body = decrypt_dm(body, raw["pubkey"], agent) rescue body
    end

    {
      channel:     "nostr",
      direction:   "inbound",
      recipient:   agent.nostr_pubkey,
      body:        body,
      external_id: raw["id"],
      metadata: {
        kind:        raw["kind"],
        from_pubkey: raw["pubkey"],
        tags:        raw["tags"],
        created_at:  raw["created_at"]
      }
    }
  end

  def decrypt_dm(content, sender_pubkey, agent)
    keypair      = build_keypair(agent)
    sender_pub   = ::Nostr::PublicKey.new(sender_pubkey)
    ::Nostr::Crypto.new.decrypt_text(keypair.private_key, sender_pub, content)
  end
end
