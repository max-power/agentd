class Admin::MessagesController < Admin::ApplicationController
  def index
    @messages = Message.includes(:agent).order(created_at: :desc)
    @messages = @messages.where(channel: params[:channel])     if params[:channel].present?
    @messages = @messages.where(direction: params[:direction]) if params[:direction].present?
    @messages = @messages.where(status: params[:status])       if params[:status].present?
    @messages = @messages.limit(100)
  end
end
