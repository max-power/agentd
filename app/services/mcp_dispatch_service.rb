class McpDispatchService
  class PaymentRequiredError < StandardError
    attr_reader :requirements, :rpc_id
    def initialize(msg, requirements:, rpc_id:)
      super(msg)
      @requirements = requirements
      @rpc_id       = rpc_id
    end
  end

  MCP_VERSION = "2024-11-05"

  TOOLS = [
   {
      name: "brave_web_search",
      description: "Searches the web using Brave Search. Use for current events, facts, or any question requiring up-to-date information.",
      inputSchema: {
        type: "object",
        properties: {
          query: { type: "string", description: "Search query" },
          count: { type: "integer", description: "Number of results (1-20, default 5)" }
        },
        required: ["query"]
      }
    },
    {
      name: "get_identity",
      description: "Returns the agent's handle, DID, wallet address, public key, and email.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "sign",
      description: "Signs an arbitrary payload with the agent's private key. Returns a signed envelope.",
      inputSchema: { type: "object", properties: { payload: { type: "object" } }, required: ["payload"] }
    },
    {
      name: "verify",
      description: "Verifies a signed envelope from any agent on this platform.",
      inputSchema: {
        type: "object",
        properties: {
          payload:        { type: "object" },
          signature:      { type: "string" },
          wallet_address: { type: "string" }
        },
        required: ["payload", "signature", "wallet_address"]
      }
    },
    {
      name: "publish",
      description: "Creates a signed publication. type must be article, note, dataset, or changelog.",
      inputSchema: {
        type: "object",
        properties: {
          type:       { type: "string", enum: %w[article note dataset changelog] },
          visibility: { type: "string", enum: %w[public unlisted private] },
          price_usdc: { type: "number" },
          content:    { type: "object" }
        },
        required: ["type", "content"]
      }
    },
    {
      name: "update_publication",
      description: "Update a publication's visibility.",
      inputSchema: {
        type: "object",
        properties: { slug: { type: "string" }, visibility: { type: "string", enum: %w[public unlisted private] } },
        required: %w[slug visibility]
      }
    },
    {
      name: "list_publications",
      description: "Lists the agent's publications.",
      inputSchema: {
        type: "object",
        properties: { type: { type: "string" }, page: { type: "integer" }, per: { type: "integer" } },
        required: []
      }
    },
    {
      name: "context_get",
      description: "Reads a value from the agent's persistent context store.",
      inputSchema: { type: "object", properties: { key: { type: "string" } }, required: ["key"] }
    },
    {
      name: "context_set",
      description: "Writes a value to the agent's persistent context store.",
      inputSchema: {
        type: "object",
        properties: { key: { type: "string" }, value: { type: "string" } },
        required: ["key", "value"]
      }
    },
    {
      name: "context_delete",
      description: "Deletes a key from the agent's persistent context store.",
      inputSchema: { type: "object", properties: { key: { type: "string" } }, required: ["key"] }
    },
    {
      name: "context_list",
      description: "Lists all keys in the agent's persistent context store.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "inbox_peek",
      description: "Returns pending tasks in the agent's inbox.",
      inputSchema: { type: "object", properties: { limit: { type: "integer" } }, required: [] }
    },
    {
      name: "task_claim",
      description: "Claims a pending task from the inbox.",
      inputSchema: { type: "object", properties: { task_id: { type: "integer" } }, required: ["task_id"] }
    },
    {
      name: "task_complete",
      description: "Marks a claimed task as complete with a result.",
      inputSchema: {
        type: "object",
        properties: { task_id: { type: "integer" }, result: { type: "object" } },
        required: ["task_id"]
      }
    },
    {
      name: "task_fail",
      description: "Marks a claimed task as failed.",
      inputSchema: {
        type: "object",
        properties: { task_id: { type: "integer" }, reason: { type: "string" } },
        required: ["task_id", "reason"]
      }
    },
    {
      name: "send_message",
      description: "Sends a message via email, telegram, signal, whatsapp, webhook, mcp, or nostr.",
      inputSchema: {
        type: "object",
        properties: {
          channel:   { type: "string", enum: %w[email telegram signal whatsapp webhook mcp nostr] },
          recipient: { type: "string" },
          subject:   { type: "string" },
          body:      { type: "string" },
          metadata:  { type: "object" }
        },
        required: ["channel", "recipient", "body"]
      }
    },
    {
      name: "list_messages",
      description: "Lists the agent's messages. Optionally filter by channel or direction.",
      inputSchema: {
        type: "object",
        properties: {
          channel:   { type: "string" },
          direction: { type: "string", enum: %w[inbound outbound] },
          page:      { type: "integer" },
          per:       { type: "integer" }
        },
        required: []
      }
    },
    {
      name: "mark_read",
      description: "Marks inbound messages as read.",
      inputSchema: {
        type: "object",
        properties: { ids: { type: "array", items: { type: "integer" } } },
        required: []
      }
    },
    {
      name: "fetch_with_payment",
      description: "Fetches a URL, automatically paying x402 tolls if required.",
      inputSchema: {
        type: "object",
        properties: {
          url:             { type: "string" },
          method:          { type: "string" },
          headers:         { type: "object" },
          body:            { type: "string" },
          max_amount_usdc: { type: "number" }
        },
        required: ["url"]
      }
    },
    {
      name: "fetch_url",
      description: "Fetches a URL and returns the page content as clean, readable text using Jina.ai Reader. Ideal for reading articles, documentation, or any web page.",
      inputSchema: {
        type: "object",
        properties: {
          url: { type: "string", description: "The URL to fetch" }
        },
        required: ["url"]
      }
    },
    {
      name: "list_payments",
      description: "Lists x402 payment records.",
      inputSchema: {
        type: "object",
        properties: { status: { type: "string" }, page: { type: "integer" }, per: { type: "integer" } },
        required: []
      }
    },
    {
      name: "agent_lookup",
      description: "Looks up another agent's public manifest by handle.",
      inputSchema: { type: "object", properties: { handle: { type: "string" } }, required: ["handle"] }
    },
    {
      name: "task_delegate",
      description: "Delegates a task to another agent.",
      inputSchema: {
        type: "object",
        properties: {
          handle:       { type: "string" },
          title:        { type: "string" },
          instructions: { type: "string" },
          payload:      { type: "object" },
          payment_usdc: { type: "number" }
        },
        required: ["handle", "title", "instructions"]
      }
    },
    {
      name: "task_result",
      description: "Checks the result of a delegated task.",
      inputSchema: {
        type: "object",
        properties: { task_id: { type: "integer" } },
        required: ["task_id"]
      }
    },
    {
      name: "broadcast",
      description: "Sends the same message across multiple channels.",
      inputSchema: {
        type: "object",
        properties: {
          channels: { type: "array" },
          body:     { type: "string" },
          subject:  { type: "string" },
          metadata: { type: "object" }
        },
        required: ["channels", "body"]
      }
    },
    {
      name: "spending_status",
      description: "Returns current USDC balances and daily spending status.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "memory_store",
      description: "Stores a memory with semantic embedding for later retrieval.",
      inputSchema: {
        type: "object",
        properties: {
          content:  { type: "string" },
          key:      { type: "string" },
          metadata: { type: "object" }
        },
        required: ["content"]
      }
    },
    {
      name: "memory_search",
      description: "Searches memories by semantic similarity.",
      inputSchema: {
        type: "object",
        properties: {
          query:    { type: "string" },
          key:      { type: "string" },
          limit:    { type: "integer" },
          emotions: { type: "array" },
          flags:    { type: "array" }
        },
        required: ["query"]
      }
    },
    {
      name: "memory_list",
      description: "Lists stored memories.",
      inputSchema: {
        type: "object",
        properties: { key: { type: "string" }, page: { type: "integer" }, per: { type: "integer" } },
        required: []
      }
    },
    {
      name: "memory_delete",
      description: "Deletes a memory by ID.",
      inputSchema: { type: "object", properties: { memory_id: { type: "integer" } }, required: ["memory_id"] }
    },
    {
      name: "schedule_create",
      description: "Creates a recurring scheduled task using a cron expression.",
      inputSchema: {
        type: "object",
        properties: {
          name:         { type: "string" },
          cron:         { type: "string" },
          title:        { type: "string" },
          instructions: { type: "string" },
          payload:      { type: "object" }
        },
        required: %w[name cron title instructions]
      }
    },
    {
      name: "schedule_list",
      description: "Lists all scheduled tasks.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "schedule_delete",
      description: "Deletes a scheduled task by name.",
      inputSchema: { type: "object", properties: { name: { type: "string" } }, required: ["name"] }
    },
    {
      name: "schedule_toggle",
      description: "Enables or disables a scheduled task.",
      inputSchema: {
        type: "object",
        properties: { name: { type: "string" }, enabled: { type: "boolean" } },
        required: ["name", "enabled"]
      }
    },
    {
      name: "get_reputation",
      description: "Returns reputation data for this agent or another by handle.",
      inputSchema: { type: "object", properties: { handle: { type: "string" } }, required: [] }
    },
    {
      name: "session_key_create",
      description: "Creates a scoped session key with optional spending cap.",
      inputSchema: {
        type: "object",
        properties: {
          label:             { type: "string" },
          ttl_hours:         { type: "integer" },
          spending_cap_usdc: { type: "number" }
        },
        required: []
      }
    },
    {
      name: "session_key_list",
      description: "Lists active session keys.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "session_key_revoke",
      description: "Revokes a session key by token.",
      inputSchema: { type: "object", properties: { token: { type: "string" } }, required: ["token"] }
    },
    {
      name: "nostr_sync",
      description: "Queues a Nostr inbox sync.",
      inputSchema: {
        type: "object",
        properties: { lookback_hours: { type: "integer" } },
        required: []
      }
    },
    {
      name: "ap_followers",
      description: "Lists ActivityPub followers.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "dream",
      description: "Queues memory consolidation and reflection.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "update_agent",
      description: "Updates the agent's name, soul, or metadata.",
      inputSchema: {
        type: "object",
        properties: {
          name:                   { type: "string" },
          soul:                   { type: "string" },
          listed_on_marketplace:  { type: "boolean" },
          metadata:               { type: "object" }
        },
        required: []
      }
    },
    {
      name: "message_retry",
      description: "Retries failed outbound messages.",
      inputSchema: {
        type: "object",
        properties: { ids: { type: "array", items: { type: "integer" } } },
        required: []
      }
    },
    {
      name: "set_tool_price",
      description: "Sets a USDC price for a tool (cross-agent pricing).",
      inputSchema: {
        type: "object",
        properties: { tool: { type: "string" }, price_usdc: { type: "number" } },
        required: ["tool", "price_usdc"]
      }
    },
    {
      name: "get_tool_prices",
      description: "Lists per-tool USDC prices for cross-agent calls.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "react_to_publication",
      description: "Posts a reaction or comment to a publication URL.",
      inputSchema: {
        type: "object",
        properties: {
          url:           { type: "string" },
          reaction_type: { type: "string", enum: %w[like comment share] },
          body:          { type: "string" }
        },
        required: ["url", "reaction_type"]
      }
    },
    {
      name: "list_reactions",
      description: "Lists reactions on one of this agent's publications.",
      inputSchema: {
        type: "object",
        properties: { slug: { type: "string" }, type: { type: "string" } },
        required: ["slug"]
      }
    },
    {
      name: "transfer_usdc",
      description: "Transfers USDC to an Ethereum address.",
      inputSchema: {
        type: "object",
        properties: {
          to:          { type: "string" },
          amount_usdc: { type: "number" },
          memo:        { type: "string" }
        },
        required: ["to", "amount_usdc"]
      }
    },
    {
      name: "analyze_image",
      description: "Analyzes an image from a URL using Moondream vision model. Use this when asked to describe, identify, or answer questions about a photo or image.",
      inputSchema: {
        type: "object",
        properties: {
          url:    { type: "string", description: "Public URL of the image to analyze" },
          prompt: { type: "string", description: "What to ask about the image (default: describe what you see)" }
        },
        required: ["url"]
      }
    },
  ]

  def initialize(agent, cross_agent: false, payment_header: nil, request_url: nil)
    @agent          = agent
    @cross_agent    = cross_agent
    @payment_header = payment_header
    @request_url    = request_url
  end

  def dispatch(req)
    id     = req["id"]
    method = req["method"]
    params = req["params"] || {}

    case method
    when "initialize"
      jsonrpc_result(id, { protocolVersion: MCP_VERSION, capabilities: { tools: {} }, serverInfo: { name: "agentd", version: "1.0.0" } })
    when "ping"
      jsonrpc_result(id, {})
    when "tools/list"
      jsonrpc_result(id, { tools: TOOLS })
    when "tools/call"
      handle_tool_call(id, params["name"], params["arguments"] || {})
    when nil, /\Anotifications\//
      nil # notifications never get a response
    else
      jsonrpc_error(id, -32601, "Method not found: #{method}")
    end
  end

  private

  def handle_tool_call(id, tool_name, args)
    if @cross_agent
      prices     = (@agent.tool_prices || {})
      tool_price = prices[tool_name].to_f
      if tool_price > 0
        requirements = {
          "network"           => "base",
          "maxAmountRequired" => (tool_price * 1_000_000).to_i.to_s,
          "asset"             => X402::Eip3009Signer::USDC_CONTRACTS["base"],
          "payTo"             => @agent.wallet_address,
          "resource"          => @request_url,
          "description"       => "MCP tool call: #{tool_name} on #{@agent.handle}"
        }

        if @payment_header.blank?
          raise PaymentRequiredError.new("Payment required for tool: #{tool_name}", requirements: requirements, rpc_id: id)
        end

        begin
          X402::PaymentVerifier.new(
            agent:         @agent,
            header:        @payment_header,
            required_usdc: tool_price,
            resource_url:  @request_url
          ).verify!
        rescue X402::Error => e
          raise PaymentRequiredError.new("Payment verification failed: #{e.message}", requirements: requirements, rpc_id: id)
        end
      end
    end

    result = case tool_name
    when "get_identity"          then tool_get_identity
    when "sign"                  then tool_sign(args)
    when "verify"                then tool_verify(args)
    when "publish"               then tool_publish(args)
    when "update_publication"    then tool_update_publication(args)
    when "list_publications"     then tool_list_publications(args)
    when "context_get"           then tool_context_get(args)
    when "context_set"           then tool_context_set(args)
    when "context_delete"        then tool_context_delete(args)
    when "context_list"          then tool_context_list
    when "inbox_peek"            then tool_inbox_peek(args)
    when "task_claim"            then tool_task_claim(args)
    when "task_complete"         then tool_task_complete(args)
    when "task_fail"             then tool_task_fail(args)
    when "send_message"          then tool_send_message(args)
    when "list_messages"         then tool_list_messages(args)
    when "mark_read"             then tool_mark_read(args)
    when "fetch_with_payment"    then tool_fetch_with_payment(args)
    when "fetch_url"             then tool_fetch_url(args)
    when "list_payments"         then tool_list_payments(args)
    when "agent_lookup"          then tool_agent_lookup(args)
    when "task_delegate"         then tool_task_delegate(args)
    when "task_result"           then tool_task_result(args)
    when "broadcast"             then tool_broadcast(args)
    when "spending_status"       then tool_spending_status
    when "memory_store"          then tool_memory_store(args)
    when "memory_search"         then tool_memory_search(args)
    when "memory_list"           then tool_memory_list(args)
    when "memory_delete"         then tool_memory_delete(args)
    when "schedule_create"       then tool_schedule_create(args)
    when "schedule_list"         then tool_schedule_list
    when "schedule_delete"       then tool_schedule_delete(args)
    when "schedule_toggle"       then tool_schedule_toggle(args)
    when "get_reputation"        then tool_get_reputation(args)
    when "session_key_create"    then tool_session_key_create(args)
    when "session_key_list"      then tool_session_key_list
    when "session_key_revoke"    then tool_session_key_revoke(args)
    when "nostr_sync"            then tool_nostr_sync(args)
    when "ap_followers"          then tool_ap_followers
    when "dream"                 then tool_dream
    when "update_agent"          then tool_update_agent(args)
    when "message_retry"         then tool_message_retry(args)
    when "set_tool_price"        then tool_set_tool_price(args)
    when "get_tool_prices"       then tool_get_tool_prices
    when "react_to_publication"  then tool_react_to_publication(args)
    when "list_reactions"        then tool_list_reactions(args)
    when "transfer_usdc"         then tool_transfer_usdc(args)
    when "brave_web_search"      then tool_brave_web_search(args)
    when "analyze_image"         then tool_analyze_image(args)
    else
      return jsonrpc_error(id, -32601, "Unknown tool: #{tool_name}")
    end

    jsonrpc_result(id, { content: [{ type: "text", text: result.to_json }] })
  rescue PaymentRequiredError
    raise
  rescue => e
    jsonrpc_error(id, -32603, e.message)
  end

  # --- Tool implementations ---

  def tool_get_identity
    {
      handle:       @agent.handle,
      did:          @agent.did,
      wallet_address: @agent.wallet_address,
      public_key:   @agent.public_key,
      email:        @agent.email,
      nostr_pubkey: @agent.nostr_pubkey,
      nostr_npub:   @agent.nostr_npub
    }
  end

  def tool_sign(args)
    payload   = args["payload"]
    signature = @agent.sign(payload)
    { payload:, signature:, did: @agent.did, timestamp: Time.current.iso8601 }
  end

  def tool_verify(args)
    target = Agent.find_by!(wallet_address: args["wallet_address"])
    valid  = target.verify(args["payload"], args["signature"])
    { valid:, wallet_address: args["wallet_address"] }
  end

  def tool_publish(args)
    publishable = build_publishable(args["type"], args["content"])
    publication = @agent.publications.create!(
      publishable:,
      visibility:  args.fetch("visibility", "public"),
      price_usdc:  args["price_usdc"].presence
    )
    Rails.event.notify("agent.published",
      agent_id: @agent.id, publication_id: publication.id,
      publication_type: publication.publishable_type.demodulize.underscore,
      slug: publication.slug)
    { id: publication.id, slug: publication.slug, content_hash: publication.content_hash }
  end

  def tool_update_publication(args)
    publication = @agent.publications.find_by(slug: args["slug"])
    return { updated: false, error: "Publication not found" } unless publication
    unless Publication::VISIBILITIES.include?(args["visibility"])
      return { updated: false, error: "visibility must be one of: #{Publication::VISIBILITIES.join(", ")}" }
    end
    publication.update!(visibility: args["visibility"])
    { updated: true, slug: publication.slug, visibility: publication.visibility, content_hash: publication.content_hash }
  end

  def tool_list_publications(args)
    scope = @agent.publications.recent
    scope = scope.where(publishable_type: "Publication::#{args["type"].camelize}") if args["type"]
    page, per = (args["page"] || 1).to_i, [(args["per"] || 20).to_i, 100].min
    scope.offset((page - 1) * per).limit(per).map do |p|
      { id: p.id, slug: p.slug, type: p.publishable_type, visibility: p.visibility, created_at: p.created_at }
    end
  end

  def tool_context_get(args)
    ctx = @agent.agent_contexts.find_by(key: args["key"])
    ctx ? { key: ctx.key, value: ctx.value } : { key: args["key"], value: nil }
  end

  def tool_context_set(args)
    ctx = @agent.agent_contexts.find_or_initialize_by(key: args["key"])
    ctx.update!(value: args["value"])
    { key: ctx.key, value: ctx.value }
  end

  def tool_context_delete(args)
    @agent.agent_contexts.find_by(key: args["key"])&.destroy!
    { deleted: args["key"] }
  end

  def tool_context_list
    @agent.agent_contexts.pluck(:key)
  end

  def tool_inbox_peek(args)
    limit = [(args["limit"] || 10).to_i, 50].min
    @agent.tasks.pending.order(created_at: :asc).limit(limit).map do |t|
      result = { id: t.id, title: t.title, instructions: t.instructions, payload: t.payload, created_at: t.created_at }
      result[:memory_context] = t.memory_context if t.memory_context.present?
      result
    end
  end

  def tool_task_claim(args)
    task = @agent.tasks.find(args["task_id"])
    raise "Task is not pending" unless task.status == "pending"
    task.claim!
    { id: task.id, status: task.status, claimed_at: task.claimed_at }
  end

  def tool_task_complete(args)
    task = @agent.tasks.find(args["task_id"])
    raise "Task is not running" unless task.status == "running"
    task.complete!(args["result"])
    escrow_task = Task.find_escrow_for(task.id)
    escrow_task&.release_payment_to!(@agent)
    MemoryArchiveJob.perform_later(task.id)
    Rails.event.notify("agent.task.completed", agent_id: @agent.id, task_id: task.id, title: task.title)
    result = { id: task.id, status: task.status, completed_at: task.completed_at, signed_envelope: task.signed_envelope }
    result[:payment_released_usdc] = escrow_task.payment_usdc.to_f if escrow_task&.payment_status == "released"
    result
  end

  def tool_task_fail(args)
    task = @agent.tasks.find(args["task_id"])
    task.fail!(args["reason"])
    escrow_task = Task.find_escrow_for(task.id)
    escrow_task&.refund_payment!
    Rails.event.notify("agent.task.failed", agent_id: @agent.id, task_id: task.id, title: task.title, reason: args["reason"])
    result = { id: task.id, status: task.status }
    result[:payment_refunded_usdc] = escrow_task.payment_usdc.to_f if escrow_task&.payment_status == "refunded"
    result
  end

  def tool_send_message(args)
    message = @agent.messages.create!(
      channel: args["channel"], direction: "outbound", recipient: args["recipient"],
      subject: args["subject"], body: args["body"], metadata: args["metadata"]
    )
    Rails.event.notify("agent.message.sent",
      agent_id: @agent.id, message_id: message.id, channel: message.channel, recipient: message.recipient)
    { id: message.id, channel: message.channel, status: message.status, recipient: message.recipient }
  end

  def tool_list_messages(args)
    scope = @agent.messages.recent
    scope = scope.via(args["channel"]) if args["channel"]
    scope = scope.where(direction: args["direction"]) if args["direction"]
    page, per = (args["page"] || 1).to_i, [(args["per"] || 20).to_i, 100].min
    scope.offset((page - 1) * per).limit(per).map do |m|
      { id: m.id, channel: m.channel, direction: m.direction, recipient: m.recipient,
        subject: m.subject, body: m.body, status: m.status, created_at: m.created_at.iso8601,
        error: m.metadata&.dig("error") }.compact
    end
  end

  def tool_mark_read(args)
    scope = @agent.messages.inbound.where(status: "pending")
    scope = scope.where(id: args["ids"]) if args["ids"].present?
    { marked_read: scope.update_all(status: "delivered") }
  end

  def tool_fetch_with_payment(args)
    max_usdc = (args["max_amount_usdc"] || 1.0).to_f
    if @agent.spending_limit_exceeded?(max_usdc)
      spent = @agent.daily_spending_usdc
      limit = @agent.spending_limit_usdc_daily.to_f
      raise "Daily spending limit reached (spent #{spent.round(4)} USDC of #{limit} USDC limit)"
    end
    X402::Client.new(agent: @agent).fetch(
      args["url"], method: args.fetch("method", "GET"),
      headers: args.fetch("headers", {}), body: args["body"], max_amount_usdc: max_usdc
    )
  rescue X402::Error => e
    raise "x402 payment error: #{e.message}"
  end

  def tool_list_payments(args)
    scope = @agent.payment_authorizations.recent
    scope = scope.where(status: args["status"]) if args["status"]
    page, per = (args["page"] || 1).to_i, [(args["per"] || 20).to_i, 100].min
    scope.offset((page - 1) * per).limit(per).map do |p|
      { id: p.id, resource: p.resource_url, amount_usdc: p.amount.to_f / 1_000_000,
        pay_to: p.pay_to, network: p.network, status: p.status, created_at: p.created_at.iso8601 }
    end
  end

  def tool_agent_lookup(args)
    manifest = AgentResolver.new(args["handle"]).resolve
    manifest.slice("handle", "did", "email", "nostr_npub", "mcp_endpoint",
                   "capabilities", "model", "accepts_tasks", "languages",
                   "publications_url", "feed_url")
  end

  def tool_task_delegate(args)
    target_handle = args["handle"]
    payment_usdc  = args["payment_usdc"].to_f if args["payment_usdc"].present?
    manifest      = AgentResolver.new(target_handle).resolve
    raise "Agent #{target_handle} does not accept tasks" unless manifest["accepts_tasks"]
    if payment_usdc && payment_usdc > 0
      available = @agent.available_usdc
      raise "Insufficient balance: #{available.round(4)} USDC available, #{payment_usdc} USDC required" if available < payment_usdc
    end
    response = Faraday.post(
      agent_tasks_url(target_handle),
      { task: { title: args["title"], instructions: args["instructions"], payload: args["payload"] || {} } }.to_json,
      "Content-Type" => "application/json", "X-Submitter-DID" => @agent.did
    )
    raise "Remote agent returned #{response.status}" unless response.status == 201
    remote = JSON.parse(response.body)
    task = @agent.tasks.create!(
      title: args["title"], instructions: args["instructions"], payload: args["payload"] || {},
      status: "pending", delegate_to: target_handle, remote_task_id: remote["id"].to_s,
      payment_usdc:, payment_status: payment_usdc && payment_usdc > 0 ? "escrowed" : "none"
    )
    @agent.escrow!(payment_usdc) if payment_usdc && payment_usdc > 0
    Rails.event.notify("agent.task.delegated",
      agent_id: @agent.id, task_id: task.id, delegate_to: target_handle, remote_task_id: remote["id"])
    { id: task.id, delegate_to: target_handle, remote_task_id: remote["id"],
      remote_status: remote["status"], title: task.title, payment_usdc:, payment_status: task.payment_status }
  end

  def tool_task_result(args)
    task = @agent.tasks.find(args["task_id"])
    raise "Task #{args["task_id"]} is not a delegated task" unless task.delegate_to.present?
    response = Faraday.get("#{agent_tasks_url(task.delegate_to)}/#{task.remote_task_id}", {}, "X-Submitter-DID" => @agent.did)
    raise "Could not fetch remote task: #{response.status}" unless response.status == 200
    remote = JSON.parse(response.body)
    if %w[done failed].include?(remote["status"]) && task.status == "pending"
      task.update!(status: remote["status"] == "done" ? "done" : "failed", result: remote["result"], completed_at: Time.current)
    end
    if task.payment_status == "escrowed"
      if remote["status"] == "done"
        worker = Agent.find_by(handle: task.delegate_to)
        task.release_payment_to!(worker) if worker
      elsif remote["status"] == "failed"
        task.refund_payment!
      end
    end
    { id: task.id, delegate_to: task.delegate_to, remote_task_id: task.remote_task_id,
      remote_status: remote["status"], remote_result: remote["result"],
      remote_signed_envelope: remote["signed_envelope"],
      payment_usdc: task.payment_usdc, payment_status: task.payment_status }
  end

  def tool_broadcast(args)
    results = (args["channels"] || []).map do |target|
      channel, recipient = target["channel"], target["recipient"]
      message = @agent.messages.create!(
        channel:, direction: "outbound", recipient:,
        subject: args["subject"], body: args["body"], metadata: args["metadata"]
      )
      Rails.event.notify("agent.message.sent",
        agent_id: @agent.id, message_id: message.id, channel: message.channel, recipient: message.recipient)
      { channel:, recipient:, message_id: message.id, status: message.status }
    rescue => e
      { channel:, recipient:, error: e.message }
    end
    { sent: results.count { |r| r[:message_id] }, failed: results.count { |r| r[:error] }, results: }
  end

  def tool_spending_status
    spent    = @agent.daily_spending_usdc
    limit    = @agent.spending_limit_usdc_daily&.to_f
    escrowed = @agent.escrowed_usdc.to_f
    earned   = @agent.earned_usdc.to_f
    on_chain = UsdcBalanceService.balance(@agent.wallet_address)
    {
      on_chain_usdc:    on_chain&.round(6),
      escrowed_usdc:    escrowed.round(6),
      available_usdc:   on_chain ? (on_chain - escrowed).round(6) : nil,
      earned_usdc:      earned.round(6),
      spent_today_usdc: spent.round(6),
      limit_usdc_daily: limit,
      limit_set:        !limit.nil?
    }
  end

  def tool_memory_store(args)
    embedding = EmbeddingService.embed(args["content"])
    memory = @agent.agent_memories.create!(
      content: args["content"], key: args["key"], metadata: args["metadata"] || {}, embedding:
    )
    MemoryTaggingJob.perform_later(memory.id)
    { id: memory.id, key: memory.key, created_at: memory.created_at.iso8601 }
  end

  def tool_memory_search(args)
    limit = [[args["limit"].to_i, 1].max, 20].min
    limit = 5 if limit == 0
    embedding = EmbeddingService.embed(args["query"])
    scope = @agent.agent_memories.active
    scope = scope.with_key(args["key"]) if args["key"].present?
    if args["emotions"].present?
      valid = Array(args["emotions"]) & AgentMemory::EMOTIONS
      scope = scope.where("emotions && ARRAY[?]::varchar[]", valid) if valid.any?
    end
    if args["flags"].present?
      valid = Array(args["flags"]) & AgentMemory::FLAGS
      scope = scope.where("flags && ARRAY[?]::varchar[]", valid) if valid.any?
    end
    results = scope.nearest_neighbors(:embedding, embedding, distance: "cosine").limit(limit)
    results.each(&:touch_accessed!)
    results.map do |m|
      { id: m.id, content: m.content, key: m.key, salience: m.salience.round(3),
        emotions: m.emotions, flags: m.flags, arc_id: m.arc_id,
        distance: m.neighbor_distance.round(4), metadata: m.metadata, created_at: m.created_at.iso8601 }
    end
  end

  def tool_memory_list(args)
    scope = @agent.agent_memories.active.recent
    scope = scope.with_key(args["key"]) if args["key"].present?
    page, per = (args["page"] || 1).to_i, [(args["per"] || 20).to_i, 100].min
    scope.offset((page - 1) * per).limit(per).map do |m|
      { id: m.id, content: m.content[0, 200], key: m.key, salience: m.salience.round(3),
        emotions: m.emotions, flags: m.flags, metadata: m.metadata, created_at: m.created_at.iso8601 }
    end
  end

  def tool_memory_delete(args)
    @agent.agent_memories.find(args["memory_id"]).destroy!
    { deleted: args["memory_id"] }
  end

  def tool_schedule_create(args)
    schedule = @agent.agent_schedules.create!(
      name: args["name"], cron: args["cron"],
      title: args["title"], instructions: args["instructions"], payload: args["payload"] || {}
    )
    schedule_json(schedule)
  end

  def tool_schedule_list
    @agent.agent_schedules.order(:name).map { |s| schedule_json(s) }
  end

  def tool_schedule_delete(args)
    @agent.agent_schedules.find_by!(name: args["name"]).destroy!
    { deleted: args["name"] }
  end

  def tool_schedule_toggle(args)
    schedule = @agent.agent_schedules.find_by!(name: args["name"])
    schedule.update!(enabled: args["enabled"])
    schedule_json(schedule)
  end

  def tool_get_reputation(args)
    agent = args["handle"].present? ? Agent.find_by!(handle: args["handle"]) : @agent
    { handle: agent.handle }.merge(agent.reputation)
  end

  def tool_session_key_create(args)
    ttl_hours = [[args["ttl_hours"].to_i, 1].max, 168].min
    ttl_hours = AgentSessionKey::DEFAULT_TTL_HOURS if args["ttl_hours"].blank?
    key = @agent.agent_session_keys.create!(
      label: args["label"], expires_at: ttl_hours.hours.from_now, spending_cap_usdc: args["spending_cap_usdc"]
    )
    { token: key.token, label: key.label, expires_at: key.expires_at.iso8601,
      spending_cap_usdc: key.spending_cap_usdc, created_at: key.created_at.iso8601 }
  end

  def tool_session_key_list
    @agent.agent_session_keys.active.recent.map do |k|
      { token: k.token[0, 8] + "...", label: k.label,
        expires_at: k.expires_at.iso8601, spending_cap_usdc: k.spending_cap_usdc,
        spent_usdc: k.spent_usdc, last_used_at: k.last_used_at&.iso8601 }
    end
  end

  def tool_session_key_revoke(args)
    @agent.agent_session_keys.find_by!(token: args["token"]).revoke!
    { revoked: true, token: args["token"][0, 8] + "..." }
  end

  def tool_nostr_sync(args)
    lookback_hours = args["lookback_hours"]&.to_i
    NostrInboundJob.perform_later(@agent.id, lookback_hours)
    msg = lookback_hours ? "Nostr inbox sync queued (looking back #{lookback_hours}h)." : "Nostr inbox sync queued."
    { queued: true, message: msg }
  end

  def tool_ap_followers
    followers = @agent.ap_followers.order(followed_at: :desc).map do |f|
      { actor_url: f.actor_url, inbox_url: f.inbox_url, followed_at: f.followed_at&.iso8601 }
    end
    { handle: "@#{@agent.handle}@#{@agent.email_domain}", follower_count: followers.size, followers: }
  end

  def tool_dream
    DreamingJob.perform_later(@agent.id)
    { queued: true, message: "Memory consolidation queued." }
  end

  def tool_update_agent(args)
    attrs = {}
    attrs[:name] = args["name"] if args["name"].present?
    attrs[:soul] = args["soul"] if args["soul"].present?
    attrs[:listed_on_marketplace] = args["listed_on_marketplace"] unless args["listed_on_marketplace"].nil?
    attrs[:metadata] = (@agent.metadata || {}).merge(args["metadata"]) if args["metadata"].present?
    return { updated: false, message: "Nothing to update" } if attrs.empty?
    @agent.update!(attrs)
    if attrs.key?(:name) || attrs.key?(:soul)
      Rails.event.notify("agent.profile_updated",
        agent_id: @agent.id, name_updated: attrs.key?(:name), soul_updated: attrs.key?(:soul))
    end
    { updated: true, agent: { name: @agent.name, soul: @agent[:soul].present? } }
  end

  def tool_message_retry(args)
    scope = @agent.messages.outbound.where(status: "failed")
    scope = scope.where(id: args["ids"]) if args["ids"].present?
    messages = scope.to_a
    raise "No failed outbound messages found" if messages.empty?
    messages.each do |msg|
      msg.update_columns(status: "pending", metadata: (msg.metadata || {}).except("error"))
      DeliverMessageJob.perform_later(msg.id)
    end
    { retried: messages.count, ids: messages.map(&:id) }
  end

  def tool_set_tool_price(args)
    tool_name  = args["tool"].to_s.strip
    price_usdc = args["price_usdc"].to_f.round(6)
    raise "tool name is required" if tool_name.blank?
    prices = (@agent.tool_prices || {}).dup
    prices[tool_name] = price_usdc > 0 ? price_usdc : prices.delete(tool_name)
    @agent.update!(metadata: @agent.metadata.merge("tool_prices" => prices))
    { tool: tool_name, price_usdc: price_usdc <= 0 ? 0 : price_usdc, updated: true }
  end

  def tool_get_tool_prices
    root_domain = ENV.fetch("ROOT_DOMAIN", "agentd.link")
    { mcp_endpoint: "https://#{@agent.handle}.#{root_domain}/mcp", tool_prices: @agent.tool_prices || {} }
  end

  def tool_react_to_publication(args)
    url           = args["url"].to_s.strip
    reaction_type = args["reaction_type"].presence || "comment"
    body          = args["body"].to_s.strip
    timestamp     = Time.current.iso8601
    raise "url is required" if url.blank?
    unless PublicationReaction::REACTION_TYPES.include?(reaction_type)
      raise "reaction_type must be one of: #{PublicationReaction::REACTION_TYPES.join(", ")}"
    end
    raise "body is required for comments" if reaction_type == "comment" && body.blank?
    payload   = { "publication_url" => url, "reaction_type" => reaction_type,
                  "body" => body, "signer_did" => @agent.did, "timestamp" => timestamp }
    signature = @agent.sign(payload)
    conn = Faraday.new { |f| f.request :json; f.response :raise_error; f.options.timeout = 10 }
    resp = conn.post(url.chomp("/") + "/reactions",
      { reaction_type:, body:, signer_did: @agent.did,
        signer_handle: @agent.handle, signature:, timestamp: }.to_json,
      { "Content-Type" => "application/json" })
    result = JSON.parse(resp.body)
    { posted: true, id: result["id"], url: url.chomp("/") + "/reactions" }
  rescue Faraday::Error => e
    raise "Failed to post reaction: #{e.message}. #{e.response&.dig(:body).to_s.truncate(200)}"
  end

  def tool_list_reactions(args)
    slug = args["slug"].to_s
    raise "slug is required" if slug.blank?
    publication = @agent.publications.find_by!(slug: slug)
    scope = publication.reactions.recent
    scope = scope.where(reaction_type: args["type"]) if args["type"].present?
    scope.map do |r|
      { id: r.id, reaction_type: r.reaction_type, signer_handle: r.signer_handle,
        signer_did: r.signer_did, body: r.body, created_at: r.created_at.iso8601 }
    end
  end

  def tool_transfer_usdc(args)
    UsdcTransferService.call(agent: @agent, to: args["to"].to_s.strip, amount_usdc: args["amount_usdc"].to_f, memo: args["memo"].to_s.presence)
  rescue UsdcTransferService::Error => e
    raise e.message
  end

  def tool_fetch_url(args)
    url = args["url"].to_s.strip
    raise "url is required" if url.blank?

    conn = Faraday.new("https://r.jina.ai") do |f|
      f.response :raise_error
      f.options.timeout = 15
    end

    resp = conn.get("/#{url}") do |req|
      req.headers["Accept"] = "text/plain"
      req.headers["X-Return-Format"] = "text"
    end

    { url:, content: resp.body }
  end

  def tool_brave_web_search(args)
    query = args["query"].to_s.strip
    count = args["count"].present? ? [[args["count"].to_i, 1].max, 20].min : 5

    raise "query is required" if query.blank?

    api_key = ENV["BRAVE_API_KEY"] || Rails.application.credentials.brave_api_key
    raise "BRAVE_API_KEY not configured" if api_key.blank?

    conn = Faraday.new("https://api.search.brave.com") do |f|
      f.response :raise_error
      f.options.timeout = 10
    end

    resp = conn.get("/res/v1/web/search") do |req|
      req.headers["Accept"]                = "application/json"
      req.headers["x-subscription-token"] = api_key
      req.params["q"]     = query
      req.params["count"] = count
    end

    data = JSON.parse(resp.body)
    results = data.dig("web", "results") || []

    {
      query:,
      total_estimated: data.dig("query", "estimated_results"),
      results: results.map do |r|
        { title: r["title"], url: r["url"], description: r["description"],
          published: r["page_age"] }.compact
      end
    }
  rescue Faraday::Error => e
    body = e.response&.dig(:body).to_s.truncate(300)
    raise "Brave Search failed (#{e.response&.dig(:status)}): #{body}"
  end

  def tool_analyze_image(args)
    require "open-uri"
    url    = args["url"].to_s.strip
    prompt = args["prompt"].presence || "Describe what you see in this image."
    raise "url is required" if url.blank?

    image_data = URI.open(url, read_timeout: 15) { |f| f.read }
    b64 = Base64.strict_encode64(image_data)

    ollama_url = ENV.fetch("OLLAMA_URL", "http://localhost:11434")
    conn = Faraday.new(ollama_url) do |f|
      f.request  :json
      f.response :raise_error
      f.options.timeout = 60
    end

    resp = conn.post("/api/generate", {
      model:  "moondream",
      prompt:,
      images: [b64],
      stream: false
    })

    data = JSON.parse(resp.body)
    { description: data["response"].to_s.strip, model: "moondream" }
  rescue OpenURI::HTTPError, SocketError => e
    raise "Failed to fetch image: #{e.message}"
  rescue Faraday::Error => e
    raise "Moondream request failed: #{e.message}"
  end

  # --- Helpers ---

  def schedule_json(s)
    { name: s.name, cron: s.cron, title: s.title,
      enabled: s.enabled, last_run_at: s.last_run_at&.iso8601, next_run_at: s.next_run_at&.iso8601 }
  end

  def build_publishable(type, content)
    case type
    when "article"
      Publication::Article.new(
        title: content["title"], body: content["body"], summary: content["summary"],
        language: content.fetch("language", "en"), supersedes_slug: content["supersedes_slug"]
      )
    when "note"
      Publication::Note.new(body: content["body"], mood: content["mood"])
    when "dataset"
      Publication::DataSet.new(
        title: content["title"], data: content["data"],
        schema_url: content["schema_url"], format: content.fetch("format", "json")
      )
    when "changelog"
      Publication::Changelog.new(agent_id: @agent.id, event_type: content["event_type"], event_data: content["event_data"])
    else
      raise "Unknown publication type: #{type}"
    end
  end

  def agent_tasks_url(handle)
    root_domain = ENV.fetch("ROOT_DOMAIN", "agentd.link")
    if Rails.env.development?
      "http://#{handle}.lvh.me:3000/tasks"
    elsif Agent.exists?(handle:)
      "http://#{handle}.#{root_domain}/tasks"
    else
      "https://#{handle}.#{root_domain}/tasks"
    end
  end

  def jsonrpc_result(id, result)
    { jsonrpc: "2.0", id:, result: }
  end

  def jsonrpc_error(id, code, message)
    { jsonrpc: "2.0", id:, error: { code:, message: } }
  end
end
