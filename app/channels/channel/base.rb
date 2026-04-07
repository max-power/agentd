class Channel::Base
  attr_reader :message

  def initialize(message)
    @message = message
  end

  # Deliver an outbound message. Subclasses must implement.
  def deliver!
    raise NotImplementedError, "#{self.class} must implement deliver!"
  end

  # Parse a raw inbound webhook payload into message field hashes.
  # Returns an array of attribute hashes (one payload can yield multiple messages).
  def self.parse_inbound(params, agent:)
    raise NotImplementedError, "#{self.class} must implement parse_inbound"
  end

  protected

  def mark_sent!(external_id: nil)
    message.update!(status: "sent", external_id:)
  end

  def mark_failed!(error)
    message.update!(status: "failed", metadata: (message.metadata || {}).merge("error" => error.to_s))
  end
end
