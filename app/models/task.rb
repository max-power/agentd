class Task < ApplicationRecord
  include SignedEnvelope

  belongs_to :agent

  STATUSES = %w[pending running done failed].freeze

  validates :title, :instructions, presence: true
  validates :status, inclusion: { in: STATUSES }

  before_validation -> { self.status ||= "pending" }

  scope :pending, -> { where(status: "pending") }
  scope :for_agent, ->(agent) { where(agent: agent) }

  def claim!
    update!(status: "running", claimed_at: Time.current)
  end

  def complete!(result_data)
    update!(
      status: "done",
      result: result_data,
      completed_at: Time.current,
      signed_envelope: build_result_envelope(result_data)
    )
  end

  def fail!(reason)
    update!(
      status: "failed",
      result: { error: reason },
      completed_at: Time.current
    )
  end

  private

  def envelope_payload
    {
      agent_did:    agent.did,
      task_title:   title,
      status:       status,
      created_at:   created_at&.iso8601
    }
  end

  def build_result_envelope(result_data)
    payload = envelope_payload.merge("result" => result_data, "completed_at" => Time.current.iso8601)
    {
      "payload"   => payload,
      "signature" => agent.sign(payload),
      "did"       => agent.did,
      "timestamp" => Time.current.iso8601
    }
  end
end
