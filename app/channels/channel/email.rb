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
    [{
      channel:     "email",
      direction:   "inbound",
      recipient:   params["ToFull"]&.first&.dig("Email") || agent.email,
      subject:     params["Subject"],
      body:        params["TextBody"] || params["StrippedTextReply"] || params["HtmlBody"],
      external_id: params["MessageID"],
      metadata: {
        from:         params["From"],
        from_name:    params["FromName"],
        reply_to:     params["ReplyTo"],
        cc:           params["CcFull"],
        message_id:   params["MessageID"],
        raw_headers:  params["Headers"]
      }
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
    domain = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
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
