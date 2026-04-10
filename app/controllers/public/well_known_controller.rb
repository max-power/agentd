class Public::WellKnownController < Public::BaseController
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
    render json: @agent.as_manifest(base_url: "#{request.scheme}://#{request.host}")
  end

  private

end
