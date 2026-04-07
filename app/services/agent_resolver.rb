# Fetches and caches a remote agent's manifest from /.well-known/agent.json.
class AgentResolver
  CACHE_TTL = 5.minutes

  def initialize(handle)
    @handle = handle
  end

  def resolve
    Rails.cache.fetch("agent_manifest:#{@handle}", expires_in: CACHE_TTL) do
      fetch_manifest
    end
  end

  private

  def fetch_manifest
    response = Faraday.get(manifest_url)
    raise "Could not reach agent manifest at #{manifest_url} (#{response.status})" unless response.success?

    parsed = JSON.parse(response.body)
    raise "Missing mcp_endpoint in agent manifest for #{@handle}" unless parsed["mcp_endpoint"]
    parsed
  rescue JSON::ParserError
    raise "Invalid agent manifest at #{manifest_url}"
  end

  def manifest_url
    if Rails.env.development?
      "http://#{@handle}.lvh.me:3000/.well-known/agent.json"
    else
      root_domain = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
      "https://#{@handle}.#{root_domain}/.well-known/agent.json"
    end
  end
end
