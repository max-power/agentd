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
    "agent.task.delegated"   => "task_delegated",
    "agent.profile_updated"  => "profile_updated",
    "agent.reaction.posted"  => "reaction_posted"
  }.freeze

  # Fields always redacted regardless of content
  REDACT_FIELDS = %w[recipient body subject reason phone].freeze

  # Regex patterns that trigger redaction on any string value
  PII_PATTERNS = [
    /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/,       # email
    /\A\+?[\d\s\-().]{7,20}\z/,            # phone number
    /\A\d{6,20}\z/                          # numeric chat/user ID
  ].freeze

  def emit(event)
    agent = Agent.find_by(id: event.dig(:payload, :agent_id))
    return unless agent

    event_type = EVENT_TYPES[event[:name]] || event[:name].sub("agent.", "")
    raw_data   = event[:payload].except(:agent_id).merge(occurred_at: Time.current.iso8601)
    event_data = redact(raw_data)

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

  private

  def redact(data)
    data.transform_keys(&:to_s).transform_values.with_index do |value, i|
      key = data.keys[i].to_s
      if REDACT_FIELDS.include?(key)
        "[redacted]"
      elsif value.is_a?(String) && PII_PATTERNS.any? { |p| p.match?(value.strip) }
        "[redacted]"
      else
        value
      end
    end
  end
end
