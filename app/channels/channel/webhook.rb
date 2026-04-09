class Channel::Webhook < Channel::Base
  def deliver!
    uri = URI.parse(message.recipient)
    raise "Webhook recipient must be an HTTP/HTTPS URL, got: #{message.recipient}" unless uri.is_a?(URI::HTTP)

    payload = {
      agent_did:  message.agent.did,
      channel:    "webhook",
      body:       message.body,
      subject:    message.subject,
      metadata:   message.metadata,
      signed:     message.signed_envelope,
      timestamp:  Time.current.iso8601
    }

    response = Faraday.post(
      message.recipient,
      payload.to_json,
      "Content-Type"  => "application/json",
      "X-Agent-DID"   => message.agent.did,
      "X-Signature"   => message.signed_envelope&.dig("signature").to_s
    )

    raise "Webhook returned #{response.status}" unless response.success?

    mark_sent!(external_id: response.headers["x-message-id"])
  rescue => e
    mark_failed!(e)
    raise
  end

  def self.parse_inbound(params, agent:)
    [{
      channel:     "webhook",
      direction:   "inbound",
      recipient:   agent.handle,
      subject:     params["subject"],
      body:        params["body"] || params.to_json,
      external_id: params["id"],
      metadata:    params.except("body", "subject")
    }]
  end
end
