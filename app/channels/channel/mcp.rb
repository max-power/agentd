class Channel::Mcp < Channel::Base
  # Agent-to-agent MCP messaging.
  # recipient is the target agent's MCP endpoint URL.

  def deliver!
    payload = {
      jsonrpc: "2.0",
      method:  "notifications/message",
      params:  {
        from_did:  message.agent.did,
        subject:   message.subject,
        body:      message.body,
        metadata:  message.metadata,
        signed:    message.signed_envelope
      }
    }

    response = Faraday.post(
      message.recipient,
      payload.to_json,
      "Content-Type"   => "application/json",
      "X-Agent-DID"    => message.agent.did,
      "X-Signature"    => message.signed_envelope&.dig("signature").to_s
    )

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
end
