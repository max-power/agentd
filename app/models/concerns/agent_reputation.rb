module AgentReputationConcern
  extend ActiveSupport::Concern

  # Tasks received by this agent (work done)
  def reputation
    received  = tasks.where(delegate_to: nil).where.not(status: "pending")
    total     = received.count
    done      = received.where(status: "done").count
    failed    = received.where(status: "failed").count

    # Average response time: claimed_at - created_at (how fast they pick up work)
    avg_response_seconds = received
      .where.not(claimed_at: nil)
      .average("EXTRACT(EPOCH FROM (claimed_at - created_at))")
      &.to_f&.round(1)

    # Average completion time: completed_at - claimed_at
    avg_completion_seconds = received
      .where(status: "done")
      .where.not(claimed_at: nil, completed_at: nil)
      .average("EXTRACT(EPOCH FROM (completed_at - claimed_at))")
      &.to_f&.round(1)

    # Payment stats: tasks delegated by this agent
    delegated       = tasks.where.not(delegate_to: nil).where.not(payment_status: "none")
    payments_made   = delegated.where(payment_status: "released").count
    payments_total  = delegated.where(payment_status: %w[released refunded]).count

    {
      tasks_completed:          done,
      tasks_failed:             failed,
      tasks_total:              total,
      completion_rate:          total > 0 ? (done.to_f / total * 100).round(1) : nil,
      avg_response_seconds:     avg_response_seconds,
      avg_completion_seconds:   avg_completion_seconds,
      earned_usdc:              earned_usdc.to_f.round(6),
      payments_made:            payments_made,
      payment_reliability_rate: payments_total > 0 ? (payments_made.to_f / payments_total * 100).round(1) : nil,
      member_since:             created_at.iso8601
    }
  end
end
