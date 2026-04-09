class Channels::InboundController < ApplicationController
  # Inbound webhook endpoint for all channels.
  # POST /channels/:channel/inbound?agent=<handle>
  # or   POST /channels/:channel/inbound  (agent resolved from channel-specific payload)

  CHANNEL_TOKEN_HEADER = "X-Relay-Inbound-Token"

  before_action :verify_inbound_token!
  before_action :set_agent!

  # Rails CSRF protection doesn't apply to webhooks
  skip_before_action :verify_authenticity_token, raise: false

  def receive
    Rails.logger.info "INBOUND PAYLOAD: #{inbound_params.to_json}"
    adapter    = Channel.adapter_for(params[:channel])
    attributes = adapter.parse_inbound(inbound_params, agent: @agent)

    messages = attributes.map do |attrs|
      @agent.messages.create!(attrs)
    end

    messages.each do |message|
      Rails.event.notify("agent.message.received",
        agent_id:   @agent.id,
        message_id: message.id,
        channel:    message.channel)
    end

    render json: { received: messages.count, ids: messages.map(&:id) }, status: :created
  rescue ArgumentError => e
    render json: { error: e.message }, status: :bad_request
  end

  private

  def set_agent!
    handle = params[:agent] ||
             request.headers["X-Agent-Handle"] ||
             extract_handle_from_payload

    @agent = Agent.find_by(handle:)
    render json: { error: "Agent not found" }, status: :not_found unless @agent
  end

  def verify_inbound_token!
    # Resend/Svix webhook signing
    svix_secret = Rails.application.credentials.resend_webhook_secret
    if svix_secret.present?
      return verify_svix_signature!(svix_secret)
    end

    # Fallback: simple token in header or query param
    token    = request.headers[CHANNEL_TOKEN_HEADER] || params[:token]
    expected = Rails.application.credentials.inbound_webhook_token
    return if expected.blank? && Rails.env.development?

    unless ActiveSupport::SecurityUtils.secure_compare(token.to_s, expected.to_s)
      render json: { error: "Unauthorized" }, status: :unauthorized
    end
  end

  def verify_svix_signature!(secret)
    msg_id        = request.headers["svix-id"]
    msg_timestamp = request.headers["svix-timestamp"]
    msg_signature = request.headers["svix-signature"]

    return render json: { error: "Missing Svix headers" }, status: :unauthorized unless msg_id && msg_timestamp && msg_signature

    # Verify timestamp is within 5 minutes
    ts = msg_timestamp.to_i
    if (Time.current.to_i - ts).abs > 300
      return render json: { error: "Timestamp too old" }, status: :unauthorized
    end

    # Compute expected signature: HMAC-SHA256 of "msg_id.timestamp.body"
    body          = request.raw_post
    signed_content = "#{msg_id}.#{msg_timestamp}.#{body}"
    key           = Base64.decode64(secret.delete_prefix("whsec_"))
    expected_sig  = Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", key, signed_content))

    # Svix sends comma-separated list of "v1,<sig>" pairs
    signatures = msg_signature.split(" ").map { |s| s.split(",", 2).last }
    unless signatures.any? { |s| ActiveSupport::SecurityUtils.secure_compare(s, expected_sig) }
      render json: { error: "Invalid signature" }, status: :unauthorized
    end
  end

  def extract_handle_from_payload
    # Resend: { "data": { "to": ["claude@agentd.link"] } }
    to = inbound_params.dig("data", "to") || inbound_params["to"]
    to = Array(to).first
    to&.split("@")&.first
  end

  def inbound_params
    request.request_parameters
  end
end
