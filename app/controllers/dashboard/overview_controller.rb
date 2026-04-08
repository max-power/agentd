class Dashboard::OverviewController < Dashboard::ApplicationController
  def index
    @msg_count    = current_agent.messages.count
    @task_count   = current_agent.tasks.count
    @tasks_done   = current_agent.tasks.where(status: "done").count
    @recent_msgs  = current_agent.messages.order(created_at: :desc).limit(5)
    @recent_tasks = current_agent.tasks.order(created_at: :desc).limit(5)
  end
end
