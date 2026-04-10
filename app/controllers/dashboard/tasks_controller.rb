class Dashboard::TasksController < Dashboard::ApplicationController
  def index
    @tasks = current_agent.tasks.recent
    @tasks = @tasks.where(status: params[:status]) if params[:status].present?
    @tasks = @tasks.limit(50)
  end

  def show
    @task = current_agent.tasks.find(params[:id])
  end
end
