class Dashboard::TasksController < Dashboard::ApplicationController
  def index
    @tasks = current_agent.tasks.order(created_at: :desc)
    @tasks = @tasks.where(status: params[:status]) if params[:status].present?
    @tasks = @tasks.limit(50)
  end
end
