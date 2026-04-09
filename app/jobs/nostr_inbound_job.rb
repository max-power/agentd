require "async"
require "async/websocket/client"
require "async/http/endpoint"

# Polls a Nostr relay for mentions and DMs addressed to an agent.
# Enqueue periodically via Solid Queue recurring tasks.
class NostrInboundJob < ApplicationJob
  queue_as :default

  CONTEXT_KEY   = "system.nostr_last_sync"
  RELAY_TIMEOUT = 15 # seconds before giving up on EOSE

  def perform(agent_id = nil, lookback_hours = nil)
    if agent_id.nil?
      Agent.find_each { |a| self.class.perform_later(a.id) }
      return
    end

    agent    = Agent.find(agent_id)
    pubkey   = agent.nostr_pubkey
    since_ts = lookback_hours ? (Time.current - lookback_hours.hours).to_i : last_sync_ts(agent)

    events = fetch_events(agent, pubkey, since_ts)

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

  def fetch_events(agent, pubkey, since_ts)
    relay_urls = Rails.application.credentials.nostr_relays || Channel::NostrChannel::DEFAULT_RELAYS
    events     = []
    filter     = { kinds: [1, 4], "#p" => [pubkey], since: since_ts }

    keypair = build_keypair(agent)

    Async do |task|
      relay_urls.map do |relay_url|
        task.async do |t|
          sub_id = SecureRandom.hex(8)
          req    = ["REQ", sub_id, filter].to_json
          count  = 0

          t.with_timeout(RELAY_TIMEOUT) do
            endpoint = Async::HTTP::Endpoint.parse(relay_url, alpn_protocols: ["http/1.1"])
            Async::WebSocket::Client.connect(endpoint) do |ws|
              # NIP-42: some relays send AUTH before we even send REQ.
              # Peek at first message — if it's AUTH, authenticate then send REQ.
              # Otherwise send REQ immediately and handle AUTH inline if it arrives later.
              authenticated = false
              req_sent      = false

              send_req = lambda do
                ws.write(Protocol::WebSocket::TextMessage.generate(JSON.parse(req)))
                ws.flush
                req_sent = true
              end

              # Send REQ straight away; relay may or may not challenge us first.
              send_req.call

              while (msg = ws.read)
                data = JSON.parse(msg.to_s) rescue next

                case data[0]
                when "EVENT"
                  if data[1] == sub_id
                    count += 1
                    events << data[2]
                    Rails.logger.warn "[NostrInboundJob] #{relay_url}: EVENT kind=#{data[2]&.dig('kind')} from=#{data[2]&.dig('pubkey')&.first(12)}"
                  else
                    Rails.logger.warn "[NostrInboundJob] #{relay_url}: EVENT wrong sub #{data[1]} (expected #{sub_id})"
                  end
                when "EOSE"
                  Rails.logger.warn "[NostrInboundJob] #{relay_url}: EOSE, #{count} events (sub=#{sub_id})"
                  ws.write(Protocol::WebSocket::TextMessage.generate(["CLOSE", sub_id]))
                  ws.flush
                  break
                when "AUTH"
                  challenge = data[1]
                  Rails.logger.warn "[NostrInboundJob] #{relay_url}: AUTH challenge, signing..."
                  auth_event = build_auth_event(keypair, challenge, relay_url)
                  ws.write(Protocol::WebSocket::TextMessage.generate(["AUTH", auth_event]))
                  ws.flush
                  authenticated = true
                  # Re-send REQ with a new sub_id so the relay re-evaluates with auth
                  sub_id = SecureRandom.hex(8)
                  req    = ["REQ", sub_id, filter].to_json
                  send_req.call
                when "OK"
                  Rails.logger.warn "[NostrInboundJob] #{relay_url}: OK #{data[1..].inspect}"
                when "NOTICE"
                  Rails.logger.warn "[NostrInboundJob] #{relay_url}: NOTICE: #{data[1]}"
                end
              end
            end
          end
        rescue Async::TimeoutError
          Rails.logger.warn "[NostrInboundJob] #{relay_url}: timed out after #{RELAY_TIMEOUT}s"
        rescue => e
          Rails.logger.warn "[NostrInboundJob] #{relay_url}: #{e.class}: #{e.message}"
        end
      end.each(&:wait)
    end

    events.uniq { |e| e["id"] }
  end

  # Build a NIP-42 auth event (kind 22242) signed with the agent's keypair.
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
    {
      channel:     "nostr",
      direction:   "inbound",
      recipient:   agent.nostr_pubkey,
      body:        raw["content"],
      external_id: raw["id"],
      metadata: {
        kind:        raw["kind"],
        from_pubkey: raw["pubkey"],
        tags:        raw["tags"],
        created_at:  raw["created_at"]
      }
    }
  end
end
