class Message::DeliverySubscriber
  # Enqueues delivery when a message is created.
  # Decouples the MCP controller from knowing about DeliverMessageJob.

  def emit(event)
    DeliverMessageJob.perform_later(event.dig(:payload, :message_id))
  rescue => e
    Rails.logger.error "[DeliverySubscriber] Failed to enqueue delivery for message #{event.dig(:payload, :message_id)}: #{e.message}"
  end
end
