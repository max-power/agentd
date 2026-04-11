class Dashboard::ApplicationController < ActionController::Base
  layout "dashboard"
  before_action :require_agent_session

  private

  def require_agent_session
    unless session[:agent_id].present? && subdomain_agent_match?
      reset_session
      redirect_to dashboard_login_url(subdomain: request.subdomain), allow_other_host: true
    end
  end

  def current_agent
    @current_agent ||= Agent.find_by(id: session[:agent_id])
  end

  def subdomain_agent_match?
    return true if request.subdomain.blank?
    current_agent&.handle == request.subdomain
  end
  helper_method :current_agent

  def unread_count
    @unread_count ||= current_agent&.messages&.inbound&.pending&.count || 0
  end
  helper_method :unread_count
end
