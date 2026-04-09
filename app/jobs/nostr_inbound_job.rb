require "async"
require "async/websocket/client"
require "async/http/endpoint"

# Polls a Nostr relay for mentions and DMs addressed to an agent.
# Enqueue periodically via Solid Queue recurring tasks.
class NostrInboundJob < ApplicationJob
  queue_as :default

  CONTEXT_KEY   = "system.nostr_last_sync"
  RELAY_TIMEOUT = 15 # seconds before giving up on EOSE

  def perform(agent_id = nil)
    if agent_id.nil?
      Agent.find_each { |a| self.class.perform_later(a.id) }
      return
    end

    agent  = Agent.find(agent_id)
    pubkey = agent.nostr_pubkey
    since_ts = last_sync_ts(agent)

    events = fetch_events(pubkey, since_ts)
    return if events.empty?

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

  def fetch_events(pubkey, since_ts)
    relay_url = (Rails.application.credentials.nostr_relays || Channel::NostrChannel::DEFAULT_RELAYS).first
    events    = []
    sub_id    = SecureRandom.hex(8)
    filter    = { kinds: [1, 4], "#p" => [pubkey], since: since_ts }
    req       = ["REQ", sub_id, filter].to_json

    Async do
      endpoint = Async::HTTP::Endpoint.parse(relay_url)

      Async::WebSocket::Client.connect(endpoint) do |ws|
        ws.write(Protocol::WebSocket::TextMessage.generate(JSON.parse(req)))
        ws.flush

        while (msg = ws.read)
          data = JSON.parse(msg.to_s) rescue next

          case data[0]
          when "EVENT"
            events << data[2] if data[1] == sub_id
          when "EOSE"
            ws.write(Protocol::WebSocket::TextMessage.generate(["CLOSE", sub_id]))
            ws.flush
            break
          end
        end
      end
    end

    events
  rescue => e
    Rails.logger.error "[NostrInboundJob] #{e.class}: #{e.message}"
    []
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
