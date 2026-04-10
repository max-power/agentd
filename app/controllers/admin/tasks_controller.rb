class Admin::TasksController < Admin::ApplicationController
  def index
    @tasks  = Task.includes(:agent).recent
    @tasks  = @tasks.where(status: params[:status]) if params[:status].present?
    @tasks  = @tasks.limit(100)
  end
end
