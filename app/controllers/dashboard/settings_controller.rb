class Dashboard::SettingsController < Dashboard::ApplicationController
  def edit
    @session_keys = current_agent.agent_session_keys.active.recent
  end

  def update
    current_agent.description            = params[:description].presence
    current_agent.webhook_url            = params[:webhook_url].presence
    current_agent.signal_sender_number   = params[:signal_sender_number].presence
    current_agent.capabilities           = Array(params[:capabilities]).reject(&:blank?)
    current_agent.model                  = params[:model].presence

    limit = params[:spending_limit_usdc_daily].presence&.to_f

    listed = params[:listed_on_marketplace] == "1"

    if current_agent.update(spending_limit_usdc_daily: limit, listed_on_marketplace: listed)
      @notice = "Settings saved."
    else
      @errors = current_agent.errors.full_messages
    end
    @session_keys = current_agent.agent_session_keys.active.recent
    render :edit, status: current_agent.errors.any? ? :unprocessable_entity : :ok
  end
end
