class Task < ApplicationRecord
  include SignedEnvelope

  belongs_to :agent

  STATUSES         = %w[pending running done failed].freeze
  PAYMENT_STATUSES = %w[none escrowed released refunded].freeze

  validates :title, :instructions, presence: true
  validates :status, inclusion: { in: STATUSES }

  before_validation -> { self.status ||= "pending" }

  scope :recent,    -> { order(created_at: :desc) }
  scope :pending,   -> { where(status: "pending") }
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

  # Find the delegating side's escrowed tracking task by remote_task_id
  def self.find_escrow_for(remote_task_id)
    where(remote_task_id: remote_task_id.to_s, payment_status: "escrowed").first
  end

  def release_payment_to!(worker_agent)
    return unless payment_status == "escrowed" && payment_usdc.to_f > 0

    amount = payment_usdc.to_f
    agent.release_escrow!(amount)
    worker_agent.earn!(amount)
    update!(payment_status: "released")
  end

  def refund_payment!
    return unless payment_status == "escrowed" && payment_usdc.to_f > 0

    agent.release_escrow!(payment_usdc.to_f)
    update!(payment_status: "refunded")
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
