class Dashboard::SettingsController < Dashboard::ApplicationController
  def edit
  end

  def update
    meta = current_agent.metadata.to_h.merge(
      "description"  => params[:description].presence,
      "webhook_url"  => params[:webhook_url].presence,
      "capabilities" => Array(params[:capabilities]).reject(&:blank?),
      "model"        => params[:model].presence
    ).compact

    limit = params[:spending_limit_usdc_daily].presence&.to_f

    if current_agent.update(metadata: meta, spending_limit_usdc_daily: limit)
      @notice = "Settings saved."
      render :edit
    else
      @errors = current_agent.errors.full_messages
      render :edit, status: :unprocessable_entity
    end
  end
end
