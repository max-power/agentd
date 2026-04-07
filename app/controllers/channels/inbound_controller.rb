class Channels::InboundController < ApplicationController
  # Inbound webhook endpoint for all channels.
  # POST /channels/:channel/inbound?agent=<handle>
  # or   POST /channels/:channel/inbound  (agent resolved from channel-specific payload)

  CHANNEL_TOKEN_HEADER = "X-Relay-Inbound-Token"

  before_action :verify_inbound_token!
  before_action :set_agent!

  def receive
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
    token    = request.headers[CHANNEL_TOKEN_HEADER] || params[:token]
    expected = Rails.application.credentials.inbound_webhook_token

    # Skip verification in development if no token configured
    return if expected.blank? && Rails.env.development?

    unless ActiveSupport::SecurityUtils.secure_compare(token.to_s, expected.to_s)
      render json: { error: "Unauthorized" }, status: :unauthorized
    end
  end

  def extract_handle_from_payload
    # Some channels embed the recipient handle in their payload
    inbound_params["to"]&.split("@")&.first ||
      inbound_params.dig("ToFull", 0, "Email")&.split("@")&.first
  end

  def inbound_params
    request.request_parameters
  end
end
