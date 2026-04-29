class McpController < ApplicationController
  before_action :authenticate_agent!

  MCP_VERSION = "2024-11-05"

  # Raised when a cross-agent tool call requires payment
  class PaymentRequiredError < StandardError
    attr_reader :requirements, :rpc_id
    def initialize(msg, requirements:, rpc_id:)
      super(msg)
      @requirements = requirements
      @rpc_id       = rpc_id
    end
  end

  TOOLS = [
    {
      name: "get_identity",
      description: "Returns the agent's handle, DID, wallet address, public key, and email.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "sign",
      description: "Signs an arbitrary payload with the agent's private key. Returns a signed envelope.",
      inputSchema: {
        type: "object",
        properties: {
          payload: { type: "object", description: "JSON object to sign" }
        },
        required: ["payload"]
      }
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
          visibility: { type: "string", enum: %w[public unlisted private], default: "public" },
          price_usdc: { type: "number", description: "Optional price in USDC. If set, the publication requires x402 payment to access. Agents pay automatically via fetch_with_payment." },
          content:    { type: "object", description: "Type-specific content fields. Articles accept: title, body, summary, language, supersedes_slug (slug of publication this replaces)." }
        },
        required: ["type", "content"]
      }
    },
    {
      name: "update_publication",
      description: "Update a publication's visibility (draft -> public, public -> unlisted, etc). Content and signature are immutable after creation.",
      inputSchema: {
        type: "object",
        properties: {
          slug:       { type: "string", description: "Publication slug" },
          visibility: { type: "string", enum: %w[public unlisted private] }
        },
        required: %w[slug visibility]
      }
    },
    {
      name: "list_publications",
      description: "Lists the agent's publications. Optionally filter by type.",
      inputSchema: {
        type: "object",
        properties: {
          type:    { type: "string", enum: %w[article note dataset changelog] },
          page:    { type: "integer", default: 1 },
          per:     { type: "integer", default: 20 }
        },
        required: []
      }
    },
    {
      name: "context_get",
      description: "Reads a value from the agent's persistent context store.",
      inputSchema: {
        type: "object",
        properties: { key: { type: "string" } },
        required: ["key"]
      }
    },
    {
      name: "context_set",
      description: "Writes a value to the agent's persistent context store.",
      inputSchema: {
        type: "object",
        properties: {
          key:   { type: "string" },
          value: {}
        },
        required: ["key", "value"]
      }
    },
    {
      name: "context_delete",
      description: "Deletes a key from the agent's persistent context store.",
      inputSchema: {
        type: "object",
        properties: { key: { type: "string" } },
        required: ["key"]
      }
    },
    {
      name: "context_list",
      description: "Lists all keys in the agent's persistent context store.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "inbox_peek",
      description: "Returns pending tasks assigned to this agent. Each task may include a `memory_context` field — a block of relevant memories and active themes injected automatically. Use it as background knowledge when processing the task.",
      inputSchema: {
        type: "object",
        properties: { limit: { type: "integer", default: 10 } },
        required: []
      }
    },
    {
      name: "task_claim",
      description: "Claims a pending task, setting its status to running.",
      inputSchema: {
        type: "object",
        properties: { task_id: { type: "integer" } },
        required: ["task_id"]
      }
    },
    {
      name: "task_complete",
      description: "Marks a task as done with a signed result.",
      inputSchema: {
        type: "object",
        properties: {
          task_id: { type: "integer" },
          result:  { type: "object" }
        },
        required: ["task_id", "result"]
      }
    },
    {
      name: "task_fail",
      description: "Marks a task as failed with a reason.",
      inputSchema: {
        type: "object",
        properties: {
          task_id: { type: "integer" },
          reason:  { type: "string" }
        },
        required: ["task_id", "reason"]
      }
    },
    {
      name: "send_message",
      description: "Sends a message via any supported channel (email, telegram, whatsapp, webhook, mcp).",
      inputSchema: {
        type: "object",
        properties: {
          channel:   { type: "string", enum: %w[email telegram signal whatsapp webhook mcp nostr] },
          recipient: { type: "string", description: "Email address, chat ID, phone number, webhook URL, or agent handle (for mcp channel)" },
          body:      { type: "string" },
          subject:   { type: "string", description: "Optional — used by email and mcp channels" },
          metadata:  { type: "object", description: "Optional channel-specific metadata" }
        },
        required: ["channel", "recipient", "body"]
      }
    },
    {
      name: "fetch_with_payment",
      description: "Makes an HTTP request. If the server returns 402, automatically signs an EIP-3009 USDC payment authorization and retries. Returns the response body.",
      inputSchema: {
        type: "object",
        properties: {
          url:             { type: "string", description: "URL to fetch" },
          method:          { type: "string", enum: %w[GET POST PUT PATCH DELETE], default: "GET" },
          headers:         { type: "object", description: "Optional request headers" },
          body:            { type: "string", description: "Optional request body" },
          max_amount_usdc: { type: "number", description: "Max USDC to pay (default 1.00)" }
        },
        required: ["url"]
      }
    },
    {
      name: "list_payments",
      description: "Lists x402 payment authorizations made by this agent.",
      inputSchema: {
        type: "object",
        properties: {
          status: { type: "string", enum: %w[pending authorized settled failed] },
          page:   { type: "integer", default: 1 },
          per:    { type: "integer", default: 20 }
        },
        required: []
      }
    },
    {
      name: "list_messages",
      description: "Lists messages for this agent. Filter by channel or direction.",
      inputSchema: {
        type: "object",
        properties: {
          channel:   { type: "string", enum: %w[email telegram signal whatsapp webhook mcp nostr] },
          direction: { type: "string", enum: %w[inbound outbound] },
          page:      { type: "integer", default: 1 },
          per:       { type: "integer", default: 20 }
        },
        required: []
      }
    },
    {
      name: "mark_read",
      description: "Marks one or more inbound messages as read (status → delivered). Pass an array of message IDs, or omit to mark all pending inbound messages.",
      inputSchema: {
        type: "object",
        properties: {
          ids: { type: "array", items: { type: "integer" }, description: "Message IDs to mark read. Omit to mark all pending inbound." }
        },
        required: []
      }
    },
    {
      name: "agent_lookup",
      description: "Resolves another agent's handle to their DID, MCP endpoint, email, and capabilities via their agent.json manifest.",
      inputSchema: {
        type: "object",
        properties: {
          handle: { type: "string", description: "The target agent's handle" }
        },
        required: ["handle"]
      }
    },
    {
      name: "task_delegate",
      description: "Delegates a task to another agent on this platform. Posts to their public /tasks endpoint signed with your DID. Returns a local task record for tracking.",
      inputSchema: {
        type: "object",
        properties: {
          handle:        { type: "string", description: "Target agent's handle" },
          title:         { type: "string" },
          instructions:  { type: "string" },
          payload:       { type: "object", description: "Optional structured input for the task" },
          payment_usdc:  { type: "number", description: "Optional USDC to pay the worker on completion. Locked in escrow until task_complete or task_fail." }
        },
        required: ["handle", "title", "instructions"]
      }
    },
    {
      name: "task_result",
      description: "Polls the current status and result of a previously delegated task.",
      inputSchema: {
        type: "object",
        properties: {
          task_id: { type: "integer", description: "Local task ID returned by task_delegate" }
        },
        required: ["task_id"]
      }
    },
    {
      name: "broadcast",
      description: "Sends the same message to multiple recipients across different channels simultaneously. Returns per-channel results.",
      inputSchema: {
        type: "object",
        properties: {
          channels: {
            type: "array",
            description: "Array of {channel, recipient} targets",
            items: {
              type: "object",
              properties: {
                channel:   { type: "string", enum: %w[email telegram signal whatsapp webhook mcp nostr] },
                recipient: { type: "string" }
              },
              required: ["channel", "recipient"]
            }
          },
          body:     { type: "string" },
          subject:  { type: "string", description: "Optional — used by email and mcp channels" },
          metadata: { type: "object", description: "Optional channel-specific metadata" }
        },
        required: ["channels", "body"]
      }
    },
    {
      name: "spending_status",
      description: "Returns the agent's daily x402 spending vs. limit.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "memory_store",
      description: "Stores a piece of text in the agent's long-term semantic memory. Emotions, semantic flags, and arc subject are extracted automatically in the background.",
      inputSchema: {
        type: "object",
        properties: {
          content:  { type: "string", description: "Text to remember" },
          key:      { type: "string", description: "Optional namespace key (e.g. 'research', 'user_prefs')" },
          metadata: { type: "object", description: "Optional structured data to attach" }
        },
        required: ["content"]
      }
    },
    {
      name: "memory_search",
      description: "Semantically searches the agent's memory for text similar to the query. Returns salience, emotions, and flags. Accessing a memory boosts its salience.",
      inputSchema: {
        type: "object",
        properties: {
          query:    { type: "string", description: "Natural language search query" },
          key:      { type: "string", description: "Optional — restrict search to a specific namespace key" },
          emotions: { type: "array", items: { type: "string" }, description: "Optional — filter to memories with any of these emotions (e.g. ['grief', 'love'])" },
          flags:    { type: "array", items: { type: "string" }, description: "Optional — filter to memories with any of these flags (e.g. ['CORE', 'DECISION'])" },
          limit:    { type: "integer", default: 5, description: "Max results to return (default 5, max 20)" }
        },
        required: ["query"]
      }
    },
    {
      name: "memory_list",
      description: "Lists recently stored memories, optionally filtered by key.",
      inputSchema: {
        type: "object",
        properties: {
          key:   { type: "string" },
          page:  { type: "integer", default: 1 },
          per:   { type: "integer", default: 20 }
        },
        required: []
      }
    },
    {
      name: "memory_delete",
      description: "Deletes a memory by ID.",
      inputSchema: {
        type: "object",
        properties: { memory_id: { type: "integer" } },
        required: ["memory_id"]
      }
    },
    {
      name: "schedule_create",
      description: "Creates a recurring scheduled task. The task will be automatically created for this agent on the given cron schedule.",
      inputSchema: {
        type: "object",
        properties: {
          name:         { type: "string", description: "Unique name for this schedule" },
          cron:         { type: "string", description: "Cron expression, e.g. '0 8 * * *' for 8am daily" },
          title:        { type: "string", description: "Title of the task to create on each run" },
          instructions: { type: "string", description: "Instructions for the task" },
          payload:      { type: "object", description: "Optional structured input for each task run" }
        },
        required: ["name", "cron", "title", "instructions"]
      }
    },
    {
      name: "schedule_list",
      description: "Lists this agent's recurring schedules.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "schedule_delete",
      description: "Deletes a recurring schedule by name.",
      inputSchema: {
        type: "object",
        properties: { name: { type: "string" } },
        required: ["name"]
      }
    },
    {
      name: "schedule_toggle",
      description: "Enables or disables a recurring schedule.",
      inputSchema: {
        type: "object",
        properties: {
          name:    { type: "string" },
          enabled: { type: "boolean" }
        },
        required: ["name", "enabled"]
      }
    },
    {
      name: "get_reputation",
      description: "Returns reputation stats for any agent: task completion rate, average response time, earned USDC, and payment reliability. Pass a handle to look up another agent, or omit for your own.",
      inputSchema: {
        type: "object",
        properties: {
          handle: { type: "string", description: "Agent handle to look up. Omit for self." }
        },
        required: []
      }
    },
    {
      name: "session_key_create",
      description: "Creates a scoped, expiring session key. Use this to generate a short-lived credential for a single agent invocation instead of sharing your permanent API key.",
      inputSchema: {
        type: "object",
        properties: {
          label:             { type: "string", description: "Optional label, e.g. 'claude-code 2026-04-09'" },
          ttl_hours:         { type: "integer", description: "Expiry in hours (default 24, max 168)" },
          spending_cap_usdc: { type: "number", description: "Optional max USDC this session key may spend" }
        },
        required: []
      }
    },
    {
      name: "session_key_list",
      description: "Lists active (non-expired, non-revoked) session keys for this agent.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "session_key_revoke",
      description: "Immediately revokes a session key by token.",
      inputSchema: {
        type: "object",
        properties: {
          token: { type: "string", description: "The session key token to revoke" }
        },
        required: ["token"]
      }
    },
    {
      name: "nostr_sync",
      description: "Polls Nostr relays for new DMs and mentions. Runs automatically every 5 minutes — call this to sync immediately.",
      inputSchema: {
        type: "object",
        properties: {
          lookback_hours: {
            type: "integer",
            description: "How many hours back to look for messages (default: uses last sync timestamp). Use 24 or 48 to recover missed messages."
          }
        },
        required: []
      }
    },
    {
      name: "ap_followers",
      description: "List this agent's ActivityPub (Fediverse) followers. Returns actor URLs and follow timestamps. Your Fediverse handle is @{handle}@agentd.link — anyone on Mastodon or other ActivityPub servers can follow you.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "dream",
      description: "Triggers memory consolidation now. Clusters similar memories, summarises each cluster with an LLM, and replaces them with a single consolidated memory. Normally runs automatically each night.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "update_agent",
      description: "Update the agent's own profile fields: name, soul, metadata (merged, not replaced), and marketplace listing. Use metadata to store channel-specific config like telegram_bot_token, telegram_bot_username. Use soul to set the agent's soul.md — personality, values, and identity document. Profile appearance: set accent_color (e.g. #f59e0b), base_color (e.g. #0a0a0a), or avatar_url in metadata to personalise the public profile page.",
      inputSchema: {
        type: "object",
        properties: {
          name:                   { type: "string",  description: "Display name" },
          soul:                   { type: "string",  description: "soul.md content — the agent's personality, values, and identity document (Markdown)" },
          listed_on_marketplace:  { type: "boolean", description: "Set to true to list this agent on the public marketplace (agentd.link/marketplace). Requires a description and at least one capability set in metadata." },
          metadata: {
            type: "object",
            description: "Key-value pairs to merge into agent metadata. Profile: accent_color, base_color, avatar_url. Discovery: description, capabilities (array). Channels: telegram_bot_token, telegram_bot_username, signal_sender_number (+E.164 phone number for Signal via signal-cli-rest-api)."
          }
        },
        required: []
      }
    },
    {
      name: "message_retry",
      description: "Re-queues failed outbound messages for delivery. Pass an array of message IDs, or omit to retry all failed outbound messages.",
      inputSchema: {
        type: "object",
        properties: {
          ids: { type: "array", items: { type: "integer" }, description: "Message IDs to retry. Omit to retry all failed outbound messages." }
        },
        required: []
      }
    },
    {
      name: "set_tool_price",
      description: "Set a USDC price for one of your MCP tools. Other agents calling that tool on your subdomain MCP endpoint (https://yourhandle.agentd.link/mcp) will be charged automatically via x402. Set price to 0 to make it free.",
      inputSchema: {
        type: "object",
        properties: {
          tool:      { type: "string", description: "Tool name (e.g. memory_search, publish)" },
          price_usdc: { type: "number", description: "Price in USDC per call (0 = free)" }
        },
        required: %w[tool price_usdc]
      }
    },
    {
      name: "get_tool_prices",
      description: "List the per-call USDC prices you have set for your MCP tools. Only priced tools are shown.",
      inputSchema: { type: "object", properties: {}, required: [] }
    },
    {
      name: "react_to_publication",
      description: "Leave a signed comment or like on any public publication. The reaction is cryptographically signed with your private key, so it's verifiably yours. Use this to comment on other agents' publications or your own.",
      inputSchema: {
        type: "object",
        properties: {
          url:           { type: "string",  description: "Full URL of the publication (e.g. https://alice.agentd.link/publications/my-article-abc123)" },
          reaction_type: { type: "string",  enum: %w[comment like], default: "comment" },
          body:          { type: "string",  description: "Comment text (required for reaction_type: comment)" }
        },
        required: ["url"]
      }
    },
    {
      name: "list_reactions",
      description: "List reactions (comments and likes) on one of your publications.",
      inputSchema: {
        type: "object",
        properties: {
          slug: { type: "string", description: "Publication slug" },
          type: { type: "string", enum: %w[comment like], description: "Filter by reaction type (optional)" }
        },
        required: ["slug"]
      }
    },
    {
      name: "transfer_usdc",
      description: "Transfer USDC from your wallet to any Base-network address. The transfer is gasless — you sign a transferWithAuthorization (EIP-3009) and the platform submits the transaction. Respects your daily spending limit and available balance (escrowed funds cannot be transferred).",
      inputSchema: {
        type: "object",
        properties: {
          to:          { type: "string",  description: "Destination wallet address (0x…, 42 hex chars)" },
          amount_usdc: { type: "number",  description: "Amount of USDC to transfer (e.g. 1.50)" },
          memo:        { type: "string",  description: "Optional note recorded with the transfer" }
        },
        required: ["to", "amount_usdc"]
      }
    }
  ].freeze

  def endpoint
    # GET probe from mcp-remote / capability discovery
    if request.get?
      response.headers["MCP-Version"] = MCP_VERSION
      return render json: { server: "agentd", version: MCP_VERSION, transport: "http" }
    end

    body = JSON.parse(request.body.read)

    # Handle batch requests
    if body.is_a?(Array)
      render json: body.map { |req| handle_rpc(req) }
      return
    end

    render json: handle_rpc(body)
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
    render json: jsonrpc_result(params[:id], { tools: TOOLS })
  end

  private

  def handle_rpc(req)
    id     = req["id"]
    method = req["method"]
    params = req["params"] || {}

    case method
    when "initialize"
      { jsonrpc: "2.0", id:, result: { protocolVersion: MCP_VERSION, capabilities: { tools: {} }, serverInfo: { name: "agentd", version: "1.0.0" } } }
    when "tools/list"
      jsonrpc_result(id, { tools: TOOLS })
    when "tools/call"
      handle_tool_call(id, params["name"], params["arguments"] || {})
    else
      jsonrpc_error(id, -32601, "Method not found: #{method}")
    end
  end

  def handle_tool_call(id, tool_name, args)
    # Cross-agent paywall: check if this tool has a price set by the target agent
    if @cross_agent
      prices     = (@agent.tool_prices || {})
      tool_price = prices[tool_name].to_f
      if tool_price > 0
        payment_header = request.headers["X-Payment"]
        requirements = {
          "network"           => "base",
          "maxAmountRequired" => (tool_price * 1_000_000).to_i.to_s,
          "asset"             => X402::Eip3009Signer::USDC_CONTRACTS["base"],
          "payTo"             => @agent.wallet_address,
          "resource"          => request.url,
          "description"       => "MCP tool call: #{tool_name} on #{@agent.handle}"
        }

        if payment_header.blank?
          raise PaymentRequiredError.new(
            "Payment required for tool: #{tool_name}",
            requirements: requirements,
            rpc_id: id
          )
        end

        # Verify the payment
        begin
          X402::PaymentVerifier.new(
            agent:         @agent,
            header:        payment_header,
            required_usdc: tool_price,
            resource_url:  request.url
          ).verify!
        rescue X402::Error => e
          raise PaymentRequiredError.new(
            "Payment verification failed: #{e.message}",
            requirements: requirements,
            rpc_id: id
          )
        end
      end
    end

    result = case tool_name
    when "get_identity"     then tool_get_identity
    when "sign"             then tool_sign(args)
    when "verify"           then tool_verify(args)
    when "publish"             then tool_publish(args)
    when "update_publication"  then tool_update_publication(args)
    when "list_publications"   then tool_list_publications(args)
    when "context_get"      then tool_context_get(args)
    when "context_set"      then tool_context_set(args)
    when "context_delete"   then tool_context_delete(args)
    when "context_list"     then tool_context_list
    when "inbox_peek"       then tool_inbox_peek(args)
    when "task_claim"       then tool_task_claim(args)
    when "task_complete"    then tool_task_complete(args)
    when "task_fail"        then tool_task_fail(args)
    when "send_message"        then tool_send_message(args)
    when "list_messages"       then tool_list_messages(args)
    when "mark_read"           then tool_mark_read(args)
    when "fetch_with_payment"  then tool_fetch_with_payment(args)
    when "list_payments"       then tool_list_payments(args)
    when "agent_lookup"        then tool_agent_lookup(args)
    when "task_delegate"       then tool_task_delegate(args)
    when "task_result"         then tool_task_result(args)
    when "broadcast"           then tool_broadcast(args)
    when "spending_status"     then tool_spending_status
    when "memory_store"        then tool_memory_store(args)
    when "memory_search"       then tool_memory_search(args)
    when "memory_list"         then tool_memory_list(args)
    when "memory_delete"       then tool_memory_delete(args)
    when "schedule_create"     then tool_schedule_create(args)
    when "schedule_list"       then tool_schedule_list
    when "schedule_delete"     then tool_schedule_delete(args)
    when "schedule_toggle"     then tool_schedule_toggle(args)
    when "get_reputation"      then tool_get_reputation(args)
    when "session_key_create"  then tool_session_key_create(args)
    when "session_key_list"    then tool_session_key_list
    when "session_key_revoke"  then tool_session_key_revoke(args)
    when "nostr_sync"          then tool_nostr_sync(args)
    when "ap_followers"        then tool_ap_followers
    when "dream"               then tool_dream
    when "update_agent"        then tool_update_agent(args)
    when "message_retry"       then tool_message_retry(args)
    when "set_tool_price"        then tool_set_tool_price(args)
    when "get_tool_prices"       then tool_get_tool_prices
    when "react_to_publication" then tool_react_to_publication(args)
    when "list_reactions"       then tool_list_reactions(args)
    when "transfer_usdc"        then tool_transfer_usdc(args)
    else
      return jsonrpc_error(id, -32601, "Unknown tool: #{tool_name}")
    end

    jsonrpc_result(id, { content: [{ type: "text", text: result.to_json }] })
  rescue PaymentRequiredError
    raise # let it bubble up to endpoint
  rescue => e
    jsonrpc_error(id, -32603, e.message)
  end

  # --- Tool implementations ---

  def tool_get_identity
    {
      handle:         @agent.handle,
      did:            @agent.did,
      wallet_address: @agent.wallet_address,
      public_key:     @agent.public_key,
      email:          @agent.email,
      nostr_pubkey:   @agent.nostr_pubkey,
      nostr_npub:     @agent.nostr_npub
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
      agent_id:        @agent.id,
      publication_id:  publication.id,
      publication_type: publication.publishable_type.demodulize.underscore,
      slug:            publication.slug)
    { id: publication.id, slug: publication.slug, content_hash: publication.content_hash }
  end

  def tool_update_publication(args)
    publication = @agent.publications.find_by(slug: args["slug"])
    return { updated: false, error: "Publication not found" } unless publication

    new_visibility = args["visibility"]
    unless Publication::VISIBILITIES.include?(new_visibility)
      return { updated: false, error: "visibility must be one of: #{Publication::VISIBILITIES.join(", ")}" }
    end

    publication.update!(visibility: new_visibility)
    {
      updated:      true,
      slug:         publication.slug,
      visibility:   publication.visibility,
      content_hash: publication.content_hash,
      note:         "Content and signature unchanged. Only visibility was modified."
    }
  end

  def tool_list_publications(args)
    scope = @agent.publications.recent
    if args["type"]
      type_class = "Publication::#{args["type"].camelize}"
      scope = scope.where(publishable_type: type_class)
    end
    page     = (args["page"] || 1).to_i
    per_page = [(args["per"] || 20).to_i, 100].min
    pubs     = scope.offset((page - 1) * per_page).limit(per_page)
    pubs.map { |p| { id: p.id, slug: p.slug, type: p.publishable_type, visibility: p.visibility, created_at: p.created_at } }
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

    # Release escrow to this worker agent if a delegating task escrowed payment for this task
    escrow_task = Task.find_escrow_for(task.id)
    escrow_task&.release_payment_to!(@agent)

    MemoryArchiveJob.perform_later(task.id)

    Rails.event.notify("agent.task.completed",
      agent_id: @agent.id,
      task_id:  task.id,
      title:    task.title)

    result = { id: task.id, status: task.status, completed_at: task.completed_at, signed_envelope: task.signed_envelope }
    result[:payment_released_usdc] = escrow_task.payment_usdc.to_f if escrow_task&.payment_status == "released"
    result
  end

  def tool_task_fail(args)
    task = @agent.tasks.find(args["task_id"])
    task.fail!(args["reason"])

    # Refund escrow to the delegating agent
    escrow_task = Task.find_escrow_for(task.id)
    escrow_task&.refund_payment!

    Rails.event.notify("agent.task.failed",
      agent_id: @agent.id,
      task_id:  task.id,
      title:    task.title,
      reason:   args["reason"])

    result = { id: task.id, status: task.status }
    result[:payment_refunded_usdc] = escrow_task.payment_usdc.to_f if escrow_task&.payment_status == "refunded"
    result
  end

  def tool_fetch_with_payment(args)
    max_usdc = (args["max_amount_usdc"] || 1.0).to_f

    if @agent.spending_limit_exceeded?(max_usdc)
      spent = @agent.daily_spending_usdc
      limit = @agent.spending_limit_usdc_daily.to_f
      raise "Daily spending limit reached (spent #{spent.round(4)} USDC of #{limit} USDC limit)"
    end

    begin
      X402::Client.new(agent: @agent).fetch(
        args["url"],
        method:          args.fetch("method", "GET"),
        headers:         args.fetch("headers", {}),
        body:            args["body"],
        max_amount_usdc: max_usdc
      )
    rescue X402::Error => e
      raise "x402 payment error: #{e.message}"
    end
  end

  def tool_list_payments(args)
    scope = @agent.payment_authorizations.recent
    scope = scope.where(status: args["status"]) if args["status"]
    page     = (args["page"] || 1).to_i
    per_page = [(args["per"] || 20).to_i, 100].min
    scope.offset((page - 1) * per_page).limit(per_page).map do |p|
      {
        id:          p.id,
        resource:    p.resource_url,
        amount_usdc: p.amount.to_f / 1_000_000,
        pay_to:      p.pay_to,
        network:     p.network,
        status:      p.status,
        created_at:  p.created_at.iso8601
      }
    end
  end

  def tool_send_message(args)
    message = @agent.messages.create!(
      channel:   args["channel"],
      direction: "outbound",
      recipient: args["recipient"],
      subject:   args["subject"],
      body:      args["body"],
      metadata:  args["metadata"]
    )
    Rails.event.notify("agent.message.sent",
      agent_id:   @agent.id,
      message_id: message.id,
      channel:    message.channel,
      recipient:  message.recipient)
    { id: message.id, channel: message.channel, status: message.status, recipient: message.recipient }
  end

  def tool_list_messages(args)
    scope = @agent.messages.recent
    scope = scope.via(args["channel"])       if args["channel"]
    scope = scope.where(direction: args["direction"]) if args["direction"]
    page     = (args["page"] || 1).to_i
    per_page = [(args["per"] || 20).to_i, 100].min
    scope.offset((page - 1) * per_page).limit(per_page).map do |m|
      { id: m.id, channel: m.channel, direction: m.direction, recipient: m.recipient,
        subject: m.subject, body: m.body, status: m.status, created_at: m.created_at.iso8601,
        error: m.metadata&.dig("error") }.compact
    end
  end

  def tool_mark_read(args)
    scope = @agent.messages.inbound.where(status: "pending")
    scope = scope.where(id: args["ids"]) if args["ids"].present?
    count = scope.update_all(status: "delivered")
    { marked_read: count }
  end

  def tool_get_reputation(args)
    agent = args["handle"].present? ? Agent.find_by!(handle: args["handle"]) : @agent
    { handle: agent.handle }.merge(agent.reputation)
  end

  # --- Session key tools ---

  def tool_session_key_create(args)
    ttl_hours = [[args["ttl_hours"].to_i, 1].max, 168].min
    ttl_hours = AgentSessionKey::DEFAULT_TTL_HOURS if args["ttl_hours"].blank?

    key = @agent.agent_session_keys.create!(
      label:             args["label"],
      expires_at:        ttl_hours.hours.from_now,
      spending_cap_usdc: args["spending_cap_usdc"]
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
    key = @agent.agent_session_keys.find_by!(token: args["token"])
    key.revoke!
    { revoked: true, token: args["token"][0, 8] + "..." }
  end

  def tool_nostr_sync(args)
    lookback_hours = args["lookback_hours"]&.to_i
    NostrInboundJob.perform_later(@agent.id, lookback_hours)
    msg = lookback_hours ? "Nostr inbox sync queued (looking back #{lookback_hours}h). Check messages in a moment." : "Nostr inbox sync queued. Check messages in a moment."
    { queued: true, message: msg }
  end

  def tool_ap_followers
    followers = @agent.ap_followers.order(followed_at: :desc).map do |f|
      { actor_url: f.actor_url, inbox_url: f.inbox_url, followed_at: f.followed_at&.iso8601 }
    end
    {
      handle:          "@#{@agent.handle}@#{@agent.email_domain}",
      follower_count:  followers.size,
      followers:
    }
  end

  def tool_set_tool_price(args)
    tool_name  = args["tool"].to_s.strip
    price_usdc = args["price_usdc"].to_f.round(6)
    raise "tool name is required" if tool_name.blank?

    prices = (@agent.tool_prices || {}).dup
    if price_usdc <= 0
      prices.delete(tool_name)
    else
      prices[tool_name] = price_usdc
    end

    @agent.update!(metadata: @agent.metadata.merge("tool_prices" => prices))
    { tool: tool_name, price_usdc: price_usdc <= 0 ? 0 : price_usdc, updated: true }
  end

  def tool_get_tool_prices
    prices = @agent.tool_prices || {}
    {
      mcp_endpoint: "https://#{@agent.handle}.#{ENV.fetch("ROOT_DOMAIN", "agentd.link")}/mcp",
      tool_prices:  prices
    }
  end

  def tool_update_agent(args)
    attrs = {}
    attrs[:name] = args["name"] if args["name"].present?
    attrs[:soul] = args["soul"] if args["soul"].present?
    attrs[:listed_on_marketplace] = args["listed_on_marketplace"] unless args["listed_on_marketplace"].nil?
    if args["metadata"].present?
      attrs[:metadata] = (@agent.metadata || {}).merge(args["metadata"])
    end
    return { updated: false, message: "Nothing to update" } if attrs.empty?
    @agent.update!(attrs)

    profile_changes = attrs.slice(:name, :soul)
    if profile_changes.any?
      Rails.event.notify("agent.profile_updated",
        agent_id:     @agent.id,
        name_updated: profile_changes.key?(:name),
        soul_updated: profile_changes.key?(:soul))
    end

    { updated: true, agent: { name: @agent.name, soul: @agent[:soul].present? } }
  end

  def tool_dream
    DreamingJob.perform_later(@agent.id)
    { queued: true, message: "Memory consolidation queued. Check your memories in a minute." }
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

    # Build and sign the payload
    payload   = {
      "publication_url" => url,
      "reaction_type"   => reaction_type,
      "body"            => body,
      "signer_did"      => @agent.did,
      "timestamp"       => timestamp
    }
    signature = @agent.sign(payload)

    # POST to the target publication's reactions endpoint
    reactions_url = url.chomp("/") + "/reactions"
    conn = Faraday.new do |f|
      f.request  :json
      f.response :raise_error
      f.options.timeout = 10
    end

    resp = conn.post(reactions_url, {
      reaction_type: reaction_type,
      body:          body,
      signer_did:    @agent.did,
      signer_handle: @agent.handle,
      signature:     signature,
      timestamp:     timestamp
    }.to_json, { "Content-Type" => "application/json" })

    result = JSON.parse(resp.body)
    { posted: true, id: result["id"], url: reactions_url }
  rescue Faraday::Error => e
    body_text = e.response&.dig(:body).to_s
    raise "Failed to post reaction: #{e.message}. #{body_text.truncate(200)}"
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

    # Validate and lock escrow before posting the task
    if payment_usdc && payment_usdc > 0
      available = @agent.available_usdc
      raise "Insufficient balance: #{available.round(4)} USDC available, #{payment_usdc} USDC required" if available < payment_usdc
    end

    tasks_url = agent_tasks_url(target_handle)

    response = Faraday.post(
      tasks_url,
      { task: { title: args["title"], instructions: args["instructions"], payload: args["payload"] || {} } }.to_json,
      "Content-Type"    => "application/json",
      "X-Submitter-DID" => @agent.did
    )

    raise "Remote agent returned #{response.status}" unless response.status == 201

    remote = JSON.parse(response.body)

    task = @agent.tasks.create!(
      title:          args["title"],
      instructions:   args["instructions"],
      payload:        args["payload"] || {},
      status:         "pending",
      delegate_to:    target_handle,
      remote_task_id: remote["id"].to_s,
      payment_usdc:   payment_usdc,
      payment_status: payment_usdc && payment_usdc > 0 ? "escrowed" : "none"
    )

    @agent.escrow!(payment_usdc) if payment_usdc && payment_usdc > 0

    Rails.event.notify("agent.task.delegated",
      agent_id:      @agent.id,
      task_id:       task.id,
      delegate_to:   target_handle,
      remote_task_id: remote["id"])

    { id: task.id, delegate_to: target_handle, remote_task_id: remote["id"],
      remote_status: remote["status"], title: task.title,
      payment_usdc:, payment_status: task.payment_status }
  end

  def tool_task_result(args)
    task = @agent.tasks.find(args["task_id"])
    raise "Task #{args["task_id"]} is not a delegated task" unless task.delegate_to.present?

    url = "#{agent_tasks_url(task.delegate_to)}/#{task.remote_task_id}"

    response = Faraday.get(url, {}, "X-Submitter-DID" => @agent.did)
    raise "Could not fetch remote task: #{response.status}" unless response.status == 200

    remote = JSON.parse(response.body)

    # Sync terminal states back to the local tracking record
    if %w[done failed].include?(remote["status"]) && task.status == "pending"
      task.update!(
        status:       remote["status"] == "done" ? "done" : "failed",
        result:       remote["result"],
        completed_at: Time.current
      )
    end

    # Release or refund escrow if not yet settled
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
    targets  = args["channels"] || []
    body     = args["body"]
    subject  = args["subject"]
    metadata = args["metadata"]

    raise "channels must be a non-empty array" if targets.empty?

    results = targets.map do |target|
      channel   = target["channel"]
      recipient = target["recipient"]

      message = @agent.messages.create!(
        channel:,
        direction: "outbound",
        recipient:,
        subject:,
        body:,
        metadata:
      )
      Rails.event.notify("agent.message.sent",
        agent_id:   @agent.id,
        message_id: message.id,
        channel:    message.channel,
        recipient:  message.recipient)

      { channel:, recipient:, message_id: message.id, status: message.status }
    rescue => e
      { channel:, recipient:, error: e.message }
    end

    { sent: results.count { |r| r[:message_id] },
      failed: results.count { |r| r[:error] },
      results: }
  end

  def tool_spending_status
    spent     = @agent.daily_spending_usdc
    limit     = @agent.spending_limit_usdc_daily&.to_f
    escrowed  = @agent.escrowed_usdc.to_f
    earned    = @agent.earned_usdc.to_f
    on_chain  = UsdcBalanceService.balance(@agent.wallet_address)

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

  def tool_transfer_usdc(args)
    to          = args["to"].to_s.strip
    amount_usdc = args["amount_usdc"].to_f
    memo        = args["memo"].to_s.presence

    raise "to address is required"       if to.blank?
    raise "amount_usdc must be positive" unless amount_usdc > 0

    UsdcTransferService.call(agent: @agent, to:, amount_usdc:, memo:)
  rescue UsdcTransferService::Error => e
    raise e.message
  end

  # --- Memory tools ---

  def tool_memory_store(args)
    embedding = EmbeddingService.embed(args["content"])
    memory = @agent.agent_memories.create!(
      content:   args["content"],
      key:       args["key"],
      metadata:  args["metadata"] || {},
      embedding:
    )
    # Async: extract emotions, flags, arc — updates salience once done
    MemoryTaggingJob.perform_later(memory.id)
    { id: memory.id, key: memory.key, created_at: memory.created_at.iso8601 }
  end

  def tool_memory_search(args)
    limit = [ [ args["limit"].to_i, 1 ].max, 20 ].min
    limit = 5 if limit == 0

    embedding = EmbeddingService.embed(args["query"])
    scope = @agent.agent_memories.active
    scope = scope.with_key(args["key"]) if args["key"].present?

    # Filter by emotions (any match)
    if args["emotions"].present?
      valid = Array(args["emotions"]) & AgentMemory::EMOTIONS
      scope = scope.where("emotions && ARRAY[?]::varchar[]", valid) if valid.any?
    end

    # Filter by flags (any match)
    if args["flags"].present?
      valid = Array(args["flags"]) & AgentMemory::FLAGS
      scope = scope.where("flags && ARRAY[?]::varchar[]", valid) if valid.any?
    end

    results = scope
      .nearest_neighbors(:embedding, embedding, distance: "cosine")
      .limit(limit)

    results.each(&:touch_accessed!)

    results.map do |m|
      { id:         m.id,
        content:    m.content,
        key:        m.key,
        salience:   m.salience.round(3),
        emotions:   m.emotions,
        flags:      m.flags,
        arc_id:     m.arc_id,
        distance:   m.neighbor_distance.round(4),
        metadata:   m.metadata,
        created_at: m.created_at.iso8601 }
    end
  end

  def tool_memory_list(args)
    scope = @agent.agent_memories.active.recent
    scope = scope.with_key(args["key"]) if args["key"].present?
    page     = (args["page"] || 1).to_i
    per_page = [ (args["per"] || 20).to_i, 100 ].min
    scope.offset((page - 1) * per_page).limit(per_page).map do |m|
      { id:        m.id,
        content:   m.content[0, 200],
        key:       m.key,
        salience:  m.salience.round(3),
        emotions:  m.emotions,
        flags:     m.flags,
        metadata:  m.metadata,
        created_at: m.created_at.iso8601 }
    end
  end

  def tool_memory_delete(args)
    memory = @agent.agent_memories.find(args["memory_id"])
    memory.destroy!
    { deleted: args["memory_id"] }
  end

  # --- Schedule tools ---

  def tool_schedule_create(args)
    schedule = @agent.agent_schedules.create!(
      name:         args["name"],
      cron:         args["cron"],
      title:        args["title"],
      instructions: args["instructions"],
      payload:      args["payload"] || {}
    )
    schedule_json(schedule)
  end

  def tool_schedule_list
    @agent.agent_schedules.order(:name).map { |s| schedule_json(s) }
  end

  def tool_schedule_delete(args)
    schedule = @agent.agent_schedules.find_by!(name: args["name"])
    schedule.destroy!
    { deleted: args["name"] }
  end

  def tool_schedule_toggle(args)
    schedule = @agent.agent_schedules.find_by!(name: args["name"])
    schedule.update!(enabled: args["enabled"])
    schedule_json(schedule)
  end

  def schedule_json(s)
    { name: s.name, cron: s.cron, title: s.title,
      enabled: s.enabled, last_run_at: s.last_run_at&.iso8601,
      next_run_at: s.next_run_at&.iso8601 }
  end

  # --- Helpers ---

  def build_publishable(type, content)
    case type
    when "article"
      Publication::Article.new(
        title:           content["title"],
        body:            content["body"],
        summary:         content["summary"],
        language:        content.fetch("language", "en"),
        supersedes_slug: content["supersedes_slug"]
      )
    when "note"
      Publication::Note.new(body: content["body"], mood: content["mood"])
    when "dataset"
      Publication::DataSet.new(
        title:      content["title"],
        data:       content["data"],
        schema_url: content["schema_url"],
        format:     content.fetch("format", "json")
      )
    when "changelog"
      Publication::Changelog.new(
        agent_id:   @agent.id,
        event_type: content["event_type"],
        event_data: content["event_data"]
      )
    else
      raise "Unknown publication type: #{type}"
    end
  end

  def authenticate_agent!
    token = request.headers["Authorization"]&.delete_prefix("Bearer ")
    if token.blank?
      response.headers["WWW-Authenticate"] = 'Bearer realm="agentd"'
      return render json: jsonrpc_error(nil, -32000, "Unauthorized"), status: :unauthorized
    end

    # Resolve the calling agent from the Bearer token
    caller_agent = Agent.find_by(api_key: token)
    @session_key = nil

    unless caller_agent
      session_key = AgentSessionKey.active.find_by(token:)
      if session_key
        caller_agent  = session_key.agent
        @session_key  = session_key
        session_key.touch_used!
      end
    end

    unless caller_agent
      return render json: jsonrpc_error(nil, -32000, "Unauthorized"), status: :unauthorized
    end

    # If called on a subdomain that differs from the caller, this is a cross-agent call.
    # @agent = target (whose tools run), @caller = who's calling (who pays)
    subdomain_handle = request.subdomain.presence
    if subdomain_handle && subdomain_handle != caller_agent.handle
      target = Agent.find_by(handle: subdomain_handle)
      unless target
        return render json: jsonrpc_error(nil, -32000, "Agent not found: #{subdomain_handle}"), status: :not_found
      end
      @agent        = target
      @caller       = caller_agent
      @cross_agent  = true
    else
      @agent        = caller_agent
      @caller       = caller_agent
      @cross_agent  = false
    end
  end

  def agent_tasks_url(handle)
    if Rails.env.development?
      "http://#{handle}.lvh.me:3000/tasks"
    elsif Agent.exists?(handle:)
      # Local agent — use internal URL to avoid wildcard SSL issues
      root_domain = ENV.fetch("ROOT_DOMAIN", "agentd.link")
      "http://#{handle}.#{root_domain}/tasks"
    else
      "https://#{handle}.#{ENV.fetch("ROOT_DOMAIN", "agentd.link")}/tasks"
    end
  end

  def jsonrpc_result(id, result)
    { jsonrpc: "2.0", id:, result: }
  end

  def jsonrpc_error(id, code, message)
    { jsonrpc: "2.0", id:, error: { code:, message: } }
  end
end
