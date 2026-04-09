class Channel::Email < Channel::Base
  def deliver!
    response = resend_client.post(
      "https://api.resend.com/emails",
      {
        from:    message.agent.email,
        to:      message.recipient,
        subject: message.subject || "(no subject)",
        text:    composed_body
      }
    )
    body = JSON.parse(response.body)
    raise "Resend error: #{body["message"] || body.inspect}" if response.status >= 400

    mark_sent!(external_id: body["id"])
  rescue => e
    mark_failed!(e)
    raise
  end

  def self.parse_inbound(params, agent:)
    # Resend wraps payload in a "data" key for email.received events
    data = params["data"] || params

    to = Array(data["to"]).first || agent.email
    [{
      channel:     "email",
      direction:   "inbound",
      recipient:   to,
      subject:     data["subject"],
      body:        data["text"] || data["html"],
      external_id: data["email_id"],
      metadata: {
        from:        data["from"],
        reply_to:    data["reply_to"],
        cc:          data["cc"],
        message_id:  data["email_id"],
        raw_headers: data["headers"]
      }.compact
    }]
  end

  private

  def composed_body
    footer = [
      "",
      "---",
      "Sent by AI agent #{message.agent.handle} on behalf of its principal.",
      "Verify identity: #{agent_did_url}",
      "Signed: #{message.signed_envelope&.dig("signature")&.first(16)}..."
    ].join("\n")

    "#{message.body}#{footer}"
  end

  def agent_did_url
    domain = ENV.fetch("ROOT_DOMAIN", "agentd.link")
    "https://#{message.agent.handle}.#{domain}/.well-known/did.json"
  end

  def resend_client
    @resend_client ||= Faraday.new do |f|
      f.request  :json
      f.response :raise_error
      f.headers["Authorization"] = "Bearer #{Rails.application.credentials.resend_api_key!}"
    end
  end
end
