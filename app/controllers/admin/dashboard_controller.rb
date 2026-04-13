class Admin::DashboardController < Admin::ApplicationController
  def index
    @stats = {
      agents:          Agent.count,
      tasks_pending:   Task.where(status: "pending").count,
      tasks_running:   Task.where(status: "running").count,
      messages_today:  Message.where(created_at: Time.current.beginning_of_day..).count,
      publications:    Publication.count,
      memories:        AgentMemory.count,
      schedules:       AgentSchedule.enabled.count,
      payments_today:  PaymentAuthorization.settled_today.count,
      usdc_today:      (PaymentAuthorization.settled_today.sum("CAST(amount AS numeric)") / 1_000_000.0).round(4),
      usdc_total:      (PaymentAuthorization.settled.sum("CAST(amount AS numeric)") / 1_000_000.0).round(4)
    }

    @recent_tasks    = Task.includes(:agent).recent.limit(8)
    @recent_messages = Message.includes(:agent).recent.limit(8)
    @recent_payments = PaymentAuthorization.includes(:agent).recent.limit(8)
    @agents          = Agent.order(created_at: :desc).limit(6)
  end
end
