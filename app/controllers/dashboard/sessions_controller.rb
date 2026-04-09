class Dashboard::SessionsController < ActionController::Base
  layout "landing"
  skip_before_action :verify_authenticity_token, only: :create

  def new
  end

  def create
    agent = Agent.find_by(api_key: params[:api_key].to_s.strip)
    if agent
      session[:agent_id] = agent.id
      redirect_to dashboard_root_url(subdomain: agent.handle), allow_other_host: true
    else
      @error = "Invalid API key."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    session.delete(:agent_id)
    redirect_to dashboard_login_url(subdomain: false), allow_other_host: true
  end
end
