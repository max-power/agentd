class Agent::InboundMessageSubscriber
  # Enqueues a reply job when an inbound message is received on a supported channel.

  REPLY_CHANNELS = %w[telegram].freeze

  def emit(event)
    message = Message.find_by(id: event.dig(:payload, :message_id))
    return unless message
    return unless REPLY_CHANNELS.include?(message.channel)

    InboundMessageReplyJob.perform_later(message.id)
  rescue => e
    Rails.logger.error "[InboundMessageSubscriber] Failed for event #{event.inspect}: #{e.message}"
  end
end
