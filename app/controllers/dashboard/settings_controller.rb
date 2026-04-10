class Dashboard::SettingsController < Dashboard::ApplicationController
  def edit
    @session_keys = current_agent.agent_session_keys.active.order(created_at: :desc)
  end

  def update
    current_agent.description  = params[:description].presence
    current_agent.webhook_url  = params[:webhook_url].presence
    current_agent.capabilities = Array(params[:capabilities]).reject(&:blank?)
    current_agent.model        = params[:model].presence

    limit = params[:spending_limit_usdc_daily].presence&.to_f

    if current_agent.update(spending_limit_usdc_daily: limit)
      @notice = "Settings saved."
    else
      @errors = current_agent.errors.full_messages
    end
    @session_keys = current_agent.agent_session_keys.active.order(created_at: :desc)
    render :edit, status: current_agent.errors.any? ? :unprocessable_entity : :ok
  end
end
