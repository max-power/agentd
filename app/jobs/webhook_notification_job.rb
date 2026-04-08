class WebhookNotificationJob < ApplicationJob
  queue_as :default

  MAX_ATTEMPTS = 3

  def perform(agent_id, event_name, payload, attempt: 1)
    agent       = Agent.find(agent_id)
    webhook_url = agent.metadata&.dig("webhook_url")
    return unless webhook_url.present?

    body = {
      event:     event_name,
      agent:     agent.handle,
      did:       agent.did,
      payload:,
      timestamp: Time.current.iso8601
    }

    response = Faraday.new do |f|
      f.request  :json
      f.options.timeout      = 10
      f.options.open_timeout = 5
      f.headers["X-Relay-Event"]     = event_name
      f.headers["X-Relay-Agent-Did"] = agent.did
    end.post(webhook_url, body)

    unless response.success?
      raise "Webhook returned #{response.status}"
    end
  rescue => e
    Rails.logger.warn "[WebhookNotificationJob] Attempt #{attempt}/#{MAX_ATTEMPTS} failed for #{agent_id}: #{e.message}"
    if attempt < MAX_ATTEMPTS
      WebhookNotificationJob.set(wait: (2 ** attempt).minutes)
                             .perform_later(agent_id, event_name, payload, attempt: attempt + 1)
    else
      Rails.logger.error "[WebhookNotificationJob] Giving up on webhook for agent #{agent_id} after #{MAX_ATTEMPTS} attempts"
    end
  end
end
