class Dashboard::SessionKeysController < Dashboard::ApplicationController
  def create
    ttl_hours = params[:ttl_hours].to_i.clamp(1, 168)
    cap       = params[:spending_cap_usdc].presence&.to_f

    current_agent.agent_session_keys.create!(
      label:             params[:label].presence,
      expires_at:        ttl_hours.hours.from_now,
      spending_cap_usdc: cap
    )

    redirect_to dashboard_settings_path, notice: "Session key created."
  end

  def destroy
    key = current_agent.agent_session_keys.find_by!(token: params[:token])
    key.revoke!
    redirect_to dashboard_settings_path, notice: "Session key revoked."
  end
end
