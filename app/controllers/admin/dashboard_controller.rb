class Admin::DashboardController < Admin::ApplicationController
  def index
    @stats = {
      agents:       Agent.count,
      tasks_pending: Task.where(status: "pending").count,
      tasks_running: Task.where(status: "running").count,
      messages_today: Message.where(created_at: Time.current.beginning_of_day..).count,
      publications:  Publication.count,
      memories:      AgentMemory.count,
      schedules:     AgentSchedule.enabled.count
    }

    @recent_tasks    = Task.includes(:agent).order(created_at: :desc).limit(8)
    @recent_messages = Message.includes(:agent).order(created_at: :desc).limit(8)
    @agents          = Agent.order(created_at: :desc).limit(6)
  end
end
