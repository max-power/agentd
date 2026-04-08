class Agent::WebhookSubscriber
  # Delivers all agent.* events to the agent's registered webhook_url.
  # Agents set their webhook via PATCH /agents/:id with metadata: { webhook_url: "..." }

  def emit(event)
    agent_id = event.dig(:payload, :agent_id)
    return unless agent_id

    agent = Agent.find_by(id: agent_id)
    return unless agent&.metadata&.dig("webhook_url").present?

    WebhookNotificationJob.perform_later(agent_id, event[:name], event[:payload])
  rescue => e
    Rails.logger.error "[WebhookSubscriber] Failed to enqueue for #{event[:name]}: #{e.message}"
  end
end
