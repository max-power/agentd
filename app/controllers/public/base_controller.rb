class Public::BaseController < ApplicationController
  before_action :set_agent

  private

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle:)
  rescue ActiveRecord::RecordNotFound
    render plain: "Agent not found", status: :not_found
  end
end
