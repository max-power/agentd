class Dashboard::OverviewController < Dashboard::ApplicationController
  def index
    @msg_count       = current_agent.messages.count
    @task_count      = current_agent.tasks.count
    @tasks_done      = current_agent.tasks.where(status: "done").count
    @follower_count  = current_agent.ap_followers.count
    @recent_msgs     = current_agent.messages.recent.limit(5)
    @recent_tasks    = current_agent.tasks.recent.limit(5)
    @recent_followers = current_agent.ap_followers.order(followed_at: :desc).limit(8)
  end
end
