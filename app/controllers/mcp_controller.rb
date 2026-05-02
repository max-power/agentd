class McpController < ApplicationController
  skip_before_action :verify_authenticity_token
  before_action :authenticate_agent!

  MCP_VERSION = McpDispatchService::MCP_VERSION

  # Raised when a cross-agent tool call requires payment — still used for HTTP response handling
  PaymentRequiredError = McpDispatchService::PaymentRequiredError

  def endpoint
    if request.get?
      response.headers["MCP-Version"] = MCP_VERSION
      return render json: { server: "agentd", version: MCP_VERSION, transport: "http" }
    end

    body = JSON.parse(request.body.read)
    svc  = build_service

    if body.is_a?(Array)
      render json: body.filter_map { |req| svc.dispatch(req) }
      return
    end

    result = svc.dispatch(body)
    render json: result
  rescue PaymentRequiredError => e
    response.set_header("X-Payment-Requirements", e.requirements.to_json)
    render json: jsonrpc_error(e.rpc_id, -32402, e.message), status: :payment_required
  rescue JSON::ParserError
    render json: jsonrpc_error(nil, -32700, "Parse error")
  end

  def initialize_session
    render json: {
      jsonrpc: "2.0",
      id: params[:id],
      result: {
        protocolVersion: MCP_VERSION,
        capabilities: { tools: {} },
        serverInfo: { name: "agentd", version: "1.0.0" }
      }
    }
  end

  def list_tools
    render json: jsonrpc_result(params[:id], { tools: McpDispatchService::TOOLS })
  end

  private

  def build_service
    McpDispatchService.new(
      @agent,
      cross_agent:     @cross_agent,
      payment_header:  request.headers["X-Payment"],
      request_url:     request.url
    )
  end

  def authenticate_agent!
    token = request.headers["Authorization"]&.delete_prefix("Bearer ")
    if token.blank?
      response.headers["WWW-Authenticate"] = 'Bearer realm="agentd"'
      return render json: jsonrpc_error(nil, -32000, "Unauthorized"), status: :unauthorized
    end

    caller_agent = Agent.find_by(api_key: token)
    @session_key = nil

    unless caller_agent
      session_key = AgentSessionKey.active.find_by(token:)
      if session_key
        caller_agent = session_key.agent
        @session_key = session_key
        session_key.touch_used!
      end
    end

    unless caller_agent
      return render json: jsonrpc_error(nil, -32000, "Unauthorized"), status: :unauthorized
    end

    subdomain_handle = request.subdomain.presence
    if subdomain_handle && subdomain_handle != caller_agent.handle
      target = Agent.find_by(handle: subdomain_handle)
      unless target
        return render json: jsonrpc_error(nil, -32000, "Agent not found: #{subdomain_handle}"), status: :not_found
      end
      @agent       = target
      @caller      = caller_agent
      @cross_agent = true
    else
      @agent       = caller_agent
      @caller      = caller_agent
      @cross_agent = false
    end
  end

  def jsonrpc_result(id, result)
    { jsonrpc: "2.0", id:, result: }
  end

  def jsonrpc_error(id, code, message)
    { jsonrpc: "2.0", id:, error: { code:, message: } }
  end
end
