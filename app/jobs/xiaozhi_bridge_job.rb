require "faye/websocket"
require "eventmachine"

# Maintains a persistent WebSocket connection to the xiaozhi.me MCP relay on
# behalf of an agent that has `xiaozhi_mcp_token` set in their metadata.
#
# Xiaozhi sends JSON-RPC 2.0 requests over the socket; we dispatch them through
# McpDispatchService and send back the response. The job reconnects automatically
# if the socket drops.
#
# Start for a single agent:
#   XiaozhiBridgeJob.perform_later(agent_id)
#
# Start for all configured agents:
#   XiaozhiBridgeJob.perform_later
class XiaozhiBridgeJob < ApplicationJob
  queue_as :default

  XIAOZHI_WSS    = "wss://api.xiaozhi.me/mcp/"
  RECONNECT_DELAY = 10  # seconds between reconnect attempts
  HEARTBEAT_KEY  = "system.xiaozhi_bridge_heartbeat"
  HEARTBEAT_TTL  = 20  # seconds — if no heartbeat update in this window, lock is stale

  def perform(agent_id = nil)
    if agent_id.nil?
      Agent.where.not(metadata: nil)
           .where("metadata ? 'xiaozhi_mcp_token'")
           .find_each { |a| self.class.perform_later(a.id) }
      return
    end

    agent = Agent.find(agent_id)
    token = agent.xiaozhi_mcp_token.to_s.strip
    if token.blank?
      Rails.logger.warn "[XiaozhiBridgeJob] agent #{agent.handle} has no xiaozhi_mcp_token, skipping"
      return
    end

    # Duplicate guard: bail if another instance is actively heartbeating
    ctx = agent.agent_contexts.find_by(key: HEARTBEAT_KEY)
    if ctx && ctx.updated_at > HEARTBEAT_TTL.seconds.ago
      Rails.logger.warn "[XiaozhiBridgeJob] #{agent.handle}: active bridge detected (heartbeat #{((Time.current - ctx.updated_at) * 1000).round}ms ago), exiting"
      return
    end

    run_bridge(agent, token)
  end

  private

  def run_bridge(agent, token)
    url    = "#{XIAOZHI_WSS}?token=#{token}"
    masked = "#{token[0, 6]}...#{token[-4..]}" rescue "?"
    Rails.logger.info "[XiaozhiBridgeJob] #{agent.handle}: connecting (token #{masked}, #{token.length} chars)"

    EM.run do
      ws = Faye::WebSocket::Client.new(url)

      # Heartbeat timer — proves this instance is alive every 10s
      beat_timer = nil
      start_heartbeat = lambda do
        beat_timer&.cancel
        beat_timer = EM.add_periodic_timer(10) do
          AgentContext.upsert(
            { agent_id: agent.id, key: HEARTBEAT_KEY, value: job_id,
              created_at: Time.current, updated_at: Time.current },
            unique_by: %i[agent_id key], update_only: %i[value updated_at]
          )
        rescue => e
          Rails.logger.warn "[XiaozhiBridgeJob] #{agent.handle}: heartbeat write failed: #{e.message}"
        end
      end

      # Silence timer — reconnect if xiaozhi stops sending pings
      silence_timer = nil
      reset_silence = lambda do
        silence_timer&.cancel
        silence_timer = EM::Timer.new(300) do
          Rails.logger.warn "[XiaozhiBridgeJob] #{agent.handle}: 5m silence, reconnecting"
          ws.close
        end
      end

      ws.on :open do
        Rails.logger.info "[XiaozhiBridgeJob] #{agent.handle}: connected"
        start_heartbeat.call
        reset_silence.call
      end

      ws.on :message do |event|
        reset_silence.call

        raw = event.data
        Rails.logger.info "[XiaozhiBridgeJob] #{agent.handle} <<< #{raw.truncate(500)}"

        begin
          msg = JSON.parse(raw)
        rescue JSON::ParserError => e
          Rails.logger.warn "[XiaozhiBridgeJob] #{agent.handle}: bad JSON: #{e.message}"
          next
        end

        agent.reload
        svc = McpDispatchService.new(agent, cross_agent: false)

        if msg.is_a?(Array)
          responses = msg.filter_map { |req| svc.dispatch(req) }
          send_ws(ws, agent, responses) if responses.any?
        else
          response = svc.dispatch(msg)
          send_ws(ws, agent, response) if response
        end
      rescue McpDispatchService::PaymentRequiredError => e
        error_response = { jsonrpc: "2.0", id: msg["id"], error: { code: -32402, message: e.message } }
        send_ws(ws, agent, error_response)
      rescue => e
        Rails.logger.error "[XiaozhiBridgeJob] #{agent.handle}: dispatch error: #{e.class} #{e.message}"
        if msg&.dig("id")
          send_ws(ws, agent, { jsonrpc: "2.0", id: msg["id"], error: { code: -32603, message: e.message } })
        end
      end

      ws.on :close do |event|
        beat_timer&.cancel
        silence_timer&.cancel
        Rails.logger.warn "[XiaozhiBridgeJob] #{agent.handle}: closed (code=#{event.code}), reconnecting in #{RECONNECT_DELAY}s"
        EM.stop
      end

      ws.on :error do |event|
        beat_timer&.cancel
        silence_timer&.cancel
        Rails.logger.error "[XiaozhiBridgeJob] #{agent.handle}: WS error: #{event.message}"
        EM.stop
      end
    end

    # Clear heartbeat so the next job starts immediately without the TTL wait
    agent.agent_contexts.find_by(key: HEARTBEAT_KEY)&.destroy

    Rails.logger.info "[XiaozhiBridgeJob] #{agent.handle}: scheduling reconnect in #{RECONNECT_DELAY}s"
    self.class.set(wait: RECONNECT_DELAY.seconds).perform_later(agent.id)
  end

  def send_ws(ws, agent, payload)
    json = payload.to_json
    Rails.logger.info "[XiaozhiBridgeJob] #{agent.handle} >>> #{json.truncate(500)}"
    ws.send(json)
  rescue => e
    Rails.logger.error "[XiaozhiBridgeJob] #{agent.handle}: send error: #{e.message}"
  end
end
