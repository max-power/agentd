class Agent::ContextSyncSubscriber
  # Keeps well-known context keys up to date automatically.
  # Agents can always read agent.context["last_payment_at"] etc. without manual bookkeeping.

  def emit(event)
    agent = Agent.find_by(id: event.dig(:payload, :agent_id))
    return unless agent

    updates = context_updates_for(event)
    return if updates.empty?

    updates.each do |key, value|
      agent.agent_contexts.find_or_initialize_by(key:).update!(value:)
    end
  rescue => e
    Rails.logger.error "[ContextSyncSubscriber] Failed to sync context for #{event[:name]}: #{e.message}"
  end

  private

  def context_updates_for(event)
    payload = event[:payload]
    now     = Time.current.iso8601

    case event[:name]
    when "agent.payment.settled"
      {
        "system.last_payment_at"     => now,
        "system.last_payment_amount" => payload[:amount_usdc],
        "system.last_payment_resource" => payload[:resource_url]
      }
    when "agent.task.completed"
      {
        "system.last_task_completed_at" => now,
        "system.last_task_id"           => payload[:task_id]
      }
    when "agent.task.failed"
      {
        "system.last_task_failed_at" => now,
        "system.last_task_id"        => payload[:task_id]
      }
    when "agent.message.received"
      {
        "system.last_message_at"      => now,
        "system.last_message_channel" => payload[:channel]
      }
    else
      {}
    end
  end
end
