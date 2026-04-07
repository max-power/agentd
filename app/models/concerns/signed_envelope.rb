module SignedEnvelope
  extend ActiveSupport::Concern

  included do
    before_create :attach_signed_envelope
  end

  def verify_envelope
    return false unless signed_envelope.present?

    agent.verify(signed_envelope["payload"], signed_envelope["signature"])
  end

  private

  def attach_signed_envelope
    payload = envelope_payload
    self.signed_envelope = {
      "payload"   => payload,
      "signature" => agent.sign(payload),
      "did"       => agent.did,
      "timestamp" => Time.current.iso8601
    }
  end

  # Override in including model to define what gets signed.
  def envelope_payload
    raise NotImplementedError, "#{self.class} must implement envelope_payload"
  end
end
