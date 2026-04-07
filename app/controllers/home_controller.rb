class HomeController < ActionController::Base
  layout "landing"

  def index
    @agent_count   = Agent.count
    @message_count = Message.count
    @task_count    = Task.count
  end
end
