class Channel::Mcp < Channel::Base
  # Agent-to-agent MCP messaging.
  # recipient is the target agent's handle (platform-internal) or a full MCP endpoint URL.

  def deliver!
    target = resolve_target

    if target.is_a?(Agent)
      # Platform-internal: write directly to the target agent's inbox
      target.messages.create!(
        channel:     "mcp",
        direction:   "inbound",
        recipient:   target.handle,
        subject:     message.subject,
        body:        message.body,
        external_id: SecureRandom.hex(8),
        metadata:    (message.metadata || {}).merge("from_did" => message.agent.did, "from_handle" => message.agent.handle)
      )
      Rails.event.notify("agent.message.received",
        agent_id:   target.id,
        message_id: message.id,
        channel:    "mcp")
    else
      # Cross-platform: POST to remote MCP endpoint
      payload = {
        jsonrpc: "2.0",
        method:  "notifications/message",
        params:  {
          from_did: message.agent.did,
          subject:  message.subject,
          body:     message.body,
          metadata: message.metadata,
          signed:   message.signed_envelope
        }
      }

      response = Faraday.post(
        target,
        payload.to_json,
        "Content-Type" => "application/json",
        "X-Agent-DID"  => message.agent.did,
        "X-Signature"  => message.signed_envelope&.dig("signature").to_s
      )

      raise "MCP endpoint returned #{response.status}: #{response.body.truncate(200)}" unless response.success?
    end

    mark_sent!(external_id: SecureRandom.hex(8))
  rescue => e
    mark_failed!(e)
    raise
  end

  def self.parse_inbound(params, agent:)
    [{
      channel:     "mcp",
      direction:   "inbound",
      recipient:   agent.handle,
      subject:     params.dig("params", "subject"),
      body:        params.dig("params", "body") || params.to_json,
      external_id: SecureRandom.hex(8),
      metadata:    params.dig("params", "metadata") || {}
    }]
  end

  private

  def resolve_target
    # If recipient looks like a URL, use it directly (cross-platform)
    return message.recipient if message.recipient.start_with?("http://", "https://")

    # Otherwise treat as a handle — look up on this platform
    Agent.find_by(handle: message.recipient) ||
      raise("MCP recipient '#{message.recipient}' not found on this platform")
  end
end
