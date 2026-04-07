class Channel::Whatsapp < Channel::Base
  # WhatsApp Cloud API (Meta) — requires a verified Business account.
  # Phone number ID and token stored in agent metadata or credentials.

  API_BASE = "https://graph.facebook.com/v19.0"

  def deliver!
    phone_number_id = message.agent.metadata&.dig("whatsapp_phone_number_id") ||
                      Rails.application.credentials.whatsapp_phone_number_id!

    response = Faraday.post(
      "#{API_BASE}/#{phone_number_id}/messages",
      {
        messaging_product: "whatsapp",
        to:                message.recipient,
        type:              "text",
        text:              { body: message.body }
      }.to_json,
      "Content-Type"  => "application/json",
      "Authorization" => "Bearer #{token}"
    )

    body = JSON.parse(response.body)
    mark_sent!(external_id: body.dig("messages", 0, "id"))
  rescue => e
    mark_failed!(e)
    raise
  end

  def self.parse_inbound(params, agent:)
    # WhatsApp Cloud API webhook format
    entries = params.dig("entry") || []
    entries.flat_map do |entry|
      (entry.dig("changes") || []).flat_map do |change|
        (change.dig("value", "messages") || []).map do |msg|
          {
            channel:     "whatsapp",
            direction:   "inbound",
            recipient:   agent.handle,
            body:        msg.dig("text", "body") || "",
            external_id: msg["id"],
            metadata: {
              from:      msg["from"],
              timestamp: msg["timestamp"],
              type:      msg["type"]
            }
          }
        end
      end
    end
  end

  private

  def token
    message.agent.metadata&.dig("whatsapp_token") ||
      Rails.application.credentials.whatsapp_token!
  end
end
