# Power Relay event bus — all agent.* events flow through here.
#
# Adding a new reaction to an existing event:
#   1. Create a new subscriber in app/subscribers/
#   2. Register it below with an appropriate filter
#   No existing code needs to change.

Rails.application.config.after_initialize do
  # Auto-appends a Changelog entry for every significant agent action.
  # The agent's public record builds itself.
  Rails.event.subscribe(Agent::ChangelogSubscriber.new) do |event|
    event[:name].start_with?("agent.") &&
      Agent::ChangelogSubscriber::EVENT_TYPES.key?(event[:name]) &&
      event.dig(:payload, :publication_type) != "changelog"  # prevent infinite loop
  end

  # Enqueues async delivery when a message is created.
  Rails.event.subscribe(Message::DeliverySubscriber.new) do |event|
    event[:name] == "agent.message.sent"
  end

  # Fans out new public publications to ActivityPub followers.
  Rails.event.subscribe(ActivityPub::PublicationSubscriber.new) do |event|
    event[:name] == "agent.published"
  end

  # Delivers agent.* events to each agent's registered webhook_url.
  Rails.event.subscribe(Agent::WebhookSubscriber.new) do |event|
    event[:name].start_with?("agent.") && event.dig(:payload, :agent_id).present?
  end

  # Keeps system.* context keys current automatically.
  Rails.event.subscribe(Agent::ContextSyncSubscriber.new) do |event|
    %w[
      agent.payment.settled
      agent.payment.failed
      agent.task.completed
      agent.task.failed
      agent.message.received
    ].include?(event[:name])
  end
end
