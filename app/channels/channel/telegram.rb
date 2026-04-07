class Channel::Telegram < Channel::Base
  API_BASE = "https://api.telegram.org"

  def deliver!
    response = client.post(
      "#{API_BASE}/bot#{token}/sendMessage",
      { chat_id: message.recipient, text: message.body, parse_mode: "Markdown" }
    )
    body = JSON.parse(response.body)
    raise "Telegram error: #{body["description"]}" unless body["ok"]

    mark_sent!(external_id: body.dig("result", "message_id")&.to_s)
  rescue => e
    mark_failed!(e)
    raise
  end

  def self.parse_inbound(params, agent:)
    updates = Array(params["message"] ? [params] : params["messages"])

    updates.map do |update|
      msg = update["message"] || update
      [{
        channel:     "telegram",
        direction:   "inbound",
        recipient:   agent.metadata&.dig("telegram_bot_username") || agent.handle,
        body:        msg.dig("text") || "",
        external_id: msg["message_id"]&.to_s,
        metadata: {
          from:    msg["from"],
          chat:    msg["chat"],
          date:    msg["date"]
        }
      }]
    end.flatten
  end

  private

  def token
    message.agent.metadata&.dig("telegram_bot_token") ||
      Rails.application.credentials.telegram_bot_token!
  end

  def client
    @client ||= Faraday.new { |f| f.request :json; f.response :raise_error }
  end
end
