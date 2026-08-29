class VisionController < ApplicationController
  skip_before_action :verify_authenticity_token
  before_action :authenticate_agent!

  # POST /vision/analyze
  # multipart/form-data: file=<image>, question=<prompt> (optional)
  # Same wire protocol xiaozhi-esp32 devices already speak for their
  # server-negotiated vision explain endpoint — lets a device point
  # explain_url_ straight at agentd instead.
  def analyze
    file = params.require(:file)
    render(plain: "file must be an uploaded file", status: :bad_request) and return unless file.respond_to?(:read)

    description = MoondreamClient.describe(image_data: file.read, prompt: params[:question])
    render plain: description
  rescue ActionController::ParameterMissing
    render plain: "file is required", status: :bad_request
  rescue Faraday::Error => e
    render plain: "Moondream request failed: #{e.message}", status: :bad_gateway
  end

  private

  def authenticate_agent!
    token = request.headers["Authorization"]&.delete_prefix("Bearer ")
    if token.blank?
      response.headers["WWW-Authenticate"] = 'Bearer realm="agentd"'
      return render plain: "Unauthorized", status: :unauthorized
    end

    @agent = Agent.find_by(api_key: token)
    @agent ||= AgentSessionKey.active.find_by(token:)&.agent
    render plain: "Unauthorized", status: :unauthorized unless @agent
  end
end
