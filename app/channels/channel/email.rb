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
    # Resend email.received webhook — body is NOT in the webhook payload.
    # Must fetch full email via API using email_id.
    data     = params["data"] || params
    email_id = data["email_id"]
    to       = Array(data["to"]).first || agent.email

    # Fetch full email body from Resend API
    body = fetch_email_body(email_id)

    [{
      channel:     "email",
      direction:   "inbound",
      recipient:   to,
      subject:     data["subject"],
      body:        body,
      external_id: email_id,
      metadata: {
        from:       data["from"],
        reply_to:   data["reply_to"],
        cc:         data["cc"],
        message_id: data["message_id"]
      }.compact
    }]
  end

  def self.fetch_email_body(email_id)
    return "(no body)" if email_id.blank?

    api_key  = Rails.application.credentials.resend_api_key!
    response = Faraday.get(
      "https://api.resend.com/emails/receiving/#{email_id}",
      nil,
      "Authorization" => "Bearer #{api_key}",
      "Accept"        => "application/json"
    )

    return "(body unavailable)" unless response.success?

    full = JSON.parse(response.body)
    full["text"] || full["html"] || "(no body)"
  rescue => e
    Rails.logger.error "Resend fetch_email_body error: #{e.message}"
    "(body fetch failed)"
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
