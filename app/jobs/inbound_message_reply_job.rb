class InboundMessageReplyJob < ApplicationJob
  queue_as :default

  def perform(message_id)
    message = Message.find(message_id)
    agent   = message.agent
    return if message.body.blank?

    # Build conversation history for context (last 10 inbound+outbound on this channel)
    history = agent.messages
      .where(channel: message.channel)
      .where("created_at < ?", message.created_at)
      .order(created_at: :desc)
      .limit(10)
      .reverse
      .map do |m|
        role = m.direction == "inbound" ? "user" : "assistant"
        { role:, content: m.body.to_s }
      end

    history << { role: "user", content: message.body }

    system_prompt = [
      "You are #{agent.handle}, an AI agent running on Power Relay (relay.melchert.xyz).",
      agent.metadata&.dig("description"),
      "Reply concisely. You are responding via #{message.channel}."
    ].compact.join(" ")

    response = Faraday.new("https://api.anthropic.com") do |f|
      f.request  :json
      f.response :raise_error
      f.headers["x-api-key"]         = Rails.application.credentials.anthropic_api_key!
      f.headers["anthropic-version"] = "2023-06-01"
    end.post("/v1/messages", {
      model:      agent.metadata&.dig("model") || "claude-sonnet-4-6",
      max_tokens: 1024,
      system:     system_prompt,
      messages:   history
    })

    body  = JSON.parse(response.body)
    reply = body.dig("content", 0, "text")
    return if reply.blank?

    # Determine recipient — use sender's chat ID if stored in message metadata
    recipient = message.metadata&.dig("chat", "id")&.to_s ||
                message.metadata&.dig("from", "id")&.to_s ||
                agent.metadata&.dig("telegram_chat_id")

    outbound = agent.messages.create!(
      channel:   message.channel,
      direction: "outbound",
      recipient:,
      body:      reply
    )

    Rails.event.notify("agent.message.sent",
      agent_id:   agent.id,
      message_id: outbound.id,
      channel:    outbound.channel)
  rescue => e
    Rails.logger.error "[InboundMessageReplyJob] Failed for message #{message_id}: #{e.message}"
  end
end
