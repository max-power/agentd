class Dashboard::MessagesController < Dashboard::ApplicationController
  def index
    @messages = current_agent.messages.order(created_at: :desc)
    @messages = @messages.where(channel: params[:channel])     if params[:channel].present?
    @messages = @messages.where(direction: params[:direction]) if params[:direction].present?
    @messages = @messages.limit(50)
  end

  def show
    @message = current_agent.messages.find(params[:id])
  end
end
