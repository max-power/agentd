class Public::WellKnownController < ApplicationController
  before_action :set_agent

  def did
    render json: {
      "@context":           "https://www.w3.org/ns/did/v1",
      "id":                 @agent.did,
      "verificationMethod": [{
        "id":                 "#{@agent.did}#controller",
        "type":               "EcdsaSecp256k1RecoveryMethod2020",
        "controller":         @agent.did,
        "blockchainAccountId": "eip155:8453:#{@agent.wallet_address}"
      }],
      "authentication":     ["#{@agent.did}#controller"],
      "service": [{
        "id":              "#{@agent.did}#mcp",
        "type":            "AgentEndpoint",
        "serviceEndpoint": "#{request.scheme}://#{ENV.fetch("ROOT_DOMAIN", "agentd.link")}/mcp"
      }]
    }
  end

  def reputation
    render json: { handle: @agent.handle, did: @agent.did }.merge(@agent.reputation)
  end

  def agent_manifest
    render json: {
      did:             @agent.did,
      handle:          @agent.handle,
      name:            @agent.name || @agent.handle,
      email:           @agent.email,
      nostr_npub:      @agent.nostr_npub,
      mcp_endpoint:    "#{request.scheme}://#{ENV.fetch("ROOT_DOMAIN", "agentd.link")}/mcp",
      capabilities:    @agent.metadata&.dig("capabilities") || [],
      model:           @agent.metadata&.dig("model"),
      accepts_tasks:   true,
      languages:       @agent.metadata&.dig("languages") || ["en"],
      publications_url: "#{request.scheme}://#{request.host}/publications",
      feed_url:         "#{request.scheme}://#{request.host}/feed.json",
      reputation_url:   "#{request.scheme}://#{request.host}/reputation.json"
    }
  end

  private

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle: handle)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end
end
