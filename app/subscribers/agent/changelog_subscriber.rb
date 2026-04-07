class Agent::ChangelogSubscriber
  # Listens to all agent.* events and appends a tamper-evident Changelog entry.
  # The agent's public Changelog builds itself — no controller has to think about it.

  EVENT_TYPES = {
    "agent.published"        => "publication_created",
    "agent.message.sent"     => "message_sent",
    "agent.message.received" => "message_received",
    "agent.task.received"    => "task_received",
    "agent.task.claimed"     => "task_claimed",
    "agent.task.completed"   => "task_completed",
    "agent.task.failed"      => "task_failed",
    "agent.payment.settled"  => "payment_settled",
    "agent.payment.failed"   => "payment_failed",
    "agent.context.set"      => "context_updated",
    "agent.task.delegated"   => "task_delegated"
  }.freeze

  def emit(event)
    agent = Agent.find_by(id: event.dig(:payload, :agent_id))
    return unless agent

    event_type = EVENT_TYPES[event[:name]] || event[:name].sub("agent.", "")
    event_data = event[:payload].except(:agent_id).merge(occurred_at: Time.current.iso8601)

    changelog = Publication::Changelog.new(
      agent_id:   agent.id,
      event_type:,
      event_data:
    )

    agent.publications.create!(
      publishable: changelog,
      visibility:  "public"
    )
  rescue => e
    Rails.logger.error "[ChangelogSubscriber] Failed to append changelog for #{event[:name]}: #{e.message}"
  end
end
