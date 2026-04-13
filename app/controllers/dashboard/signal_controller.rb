class Dashboard::SignalController < Dashboard::ApplicationController
  SIGNAL_CLI_URL = -> { ENV.fetch("SIGNAL_CLI_URL", "http://localhost:8080") }

  def show
    @health     = fetch_health
    @accounts   = fetch_accounts
    @configured = current_agent.signal_sender_number.present?
  end

  def register
    number = params[:number].to_s.strip
    use_voice = params[:use_voice] == "1"

    url = "#{SIGNAL_CLI_URL.call}/v1/register/#{CGI.escape(number)}"
    url += "?use_voice=true" if use_voice

    resp = Faraday.post(url)

    if resp.success?
      session[:signal_registering_number] = number
      flash[:notice] = "Verification code sent to #{number}. Enter it below."
    else
      flash[:alert] = "Registration failed: #{resp.body.first(200)}"
    end

    redirect_to dashboard_signal_path
  rescue => e
    flash[:alert] = "Could not reach signal-cli: #{e.message}"
    redirect_to dashboard_signal_path
  end

  def verify
    number = session[:signal_registering_number] || params[:number].to_s.strip
    code   = params[:code].to_s.strip

    resp = Faraday.post(
      "#{SIGNAL_CLI_URL.call}/v1/register/#{CGI.escape(number)}/verify/#{CGI.escape(code)}"
    )

    if resp.success?
      session.delete(:signal_registering_number)
      current_agent.update!(signal_sender_number: number)
      flash[:notice] = "#{number} registered and saved as your Signal sender number."
    else
      flash[:alert] = "Verification failed: #{resp.body.first(200)}"
    end

    redirect_to dashboard_signal_path
  rescue => e
    flash[:alert] = "Could not reach signal-cli: #{e.message}"
    redirect_to dashboard_signal_path
  end

  private

  def fetch_health
    resp = Faraday.get("#{SIGNAL_CLI_URL.call}/v1/health")
    resp.success? ? :ok : :error
  rescue
    :unreachable
  end

  def fetch_accounts
    resp = Faraday.get("#{SIGNAL_CLI_URL.call}/v1/accounts")
    resp.success? ? JSON.parse(resp.body) : []
  rescue
    []
  end
end
