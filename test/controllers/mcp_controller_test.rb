require "test_helper"

class McpControllerTest < ActionDispatch::IntegrationTest
  setup do
    @agent = build_agent(handle: "mcp-test-#{SecureRandom.hex(3)}")
  end

  # --- Authentication ---

  test "rejects requests with no token" do
    post "/mcp",
      params:  { jsonrpc: "2.0", id: 1, method: "tools/call",
                 params: { name: "get_identity", arguments: {} } }.to_json,
      headers: { "Content-Type" => "application/json" }
    assert_equal 401, response.status
  end

  test "rejects requests with invalid token" do
    post "/mcp",
      params:  { jsonrpc: "2.0", id: 1, method: "tools/call",
                 params: { name: "get_identity", arguments: {} } }.to_json,
      headers: { "Content-Type" => "application/json",
                 "Authorization" => "Bearer badtoken" }
    body = JSON.parse(response.body)
    assert body["error"].present?
  end

  # --- Protocol ---

  test "tools/list returns all tools" do
    post "/mcp",
      params:  { jsonrpc: "2.0", id: 1, method: "tools/list", params: {} }.to_json,
      headers: { "Content-Type" => "application/json",
                 "Authorization" => "Bearer #{@agent.api_key}" }
    body  = JSON.parse(response.body)
    tools = body.dig("result", "tools")
    assert tools.is_a?(Array)
    assert tools.size >= 20
    assert tools.any? { |t| t["name"] == "memory_store" }
    assert tools.any? { |t| t["name"] == "schedule_create" }
    assert tools.any? { |t| t["name"] == "broadcast" }
  end

  test "batch requests return array of results" do
    results = mcp_batch(
      [["context_set", { "key" => "batch_test", "value" => 42 }],
       ["context_get", { "key" => "batch_test" }]],
      agent: @agent
    )
    assert_equal 2, results.size
    assert results.all? { |r| r["id"].present? }
  end

  test "unknown tool returns method-not-found error" do
    result = mcp_call("nonexistent_tool", {}, agent: @agent)
    assert_equal(-32601, result["code"])
  end

  # --- Identity ---

  test "get_identity returns all identity fields" do
    result = mcp_call("get_identity", {}, agent: @agent)

    assert_equal @agent.handle,         result["handle"]
    assert_equal @agent.did,            result["did"]
    assert_equal @agent.wallet_address, result["wallet_address"]
    assert_equal @agent.nostr_npub,     result["nostr_npub"]
    assert result["public_key"].present?
  end

  # --- Sign / Verify ---

  test "sign returns a verifiable envelope" do
    payload = { "msg" => "hello world", "n" => 1 }
    signed  = mcp_call("sign", { "payload" => payload }, agent: @agent)

    assert signed["signature"].present?
    assert_equal @agent.did, signed["did"]

    verified = mcp_call("verify", {
      "payload"        => payload,
      "signature"      => signed["signature"],
      "wallet_address" => @agent.wallet_address
    }, agent: @agent)

    assert verified["valid"]
  end

  test "verify returns false for tampered payload" do
    signed = mcp_call("sign", { "payload" => { "x" => 1 } }, agent: @agent)
    result = mcp_call("verify", {
      "payload"        => { "x" => 2 },
      "signature"      => signed["signature"],
      "wallet_address" => @agent.wallet_address
    }, agent: @agent)

    assert_not result["valid"]
  end

  # --- Context store ---

  test "context_set and context_get round-trip" do
    mcp_call("context_set", { "key" => "color", "value" => "indigo" }, agent: @agent)
    result = mcp_call("context_get", { "key" => "color" }, agent: @agent)
    assert_equal "indigo", result["value"]
  end

  test "context_get returns nil for missing key" do
    result = mcp_call("context_get", { "key" => "missing_#{SecureRandom.hex}" }, agent: @agent)
    assert_nil result["value"]
  end

  test "context_delete removes key" do
    mcp_call("context_set", { "key" => "to_delete", "value" => "bye" }, agent: @agent)
    mcp_call("context_delete", { "key" => "to_delete" }, agent: @agent)
    result = mcp_call("context_get", { "key" => "to_delete" }, agent: @agent)
    assert_nil result["value"]
  end

  test "context_list returns all keys" do
    mcp_call("context_set", { "key" => "list_a", "value" => 1 }, agent: @agent)
    mcp_call("context_set", { "key" => "list_b", "value" => 2 }, agent: @agent)
    keys = mcp_call("context_list", {}, agent: @agent)
    assert_includes keys, "list_a"
    assert_includes keys, "list_b"
  end

  # --- Publish ---

  test "publish creates a note publication" do
    result = mcp_call("publish", {
      "type"    => "note",
      "content" => { "body" => "Hello from tests" }
    }, agent: @agent)
    assert result["id"].present?
    assert result["slug"].present?
    # ChangelogSubscriber also appends a changelog entry on every publish
    assert @agent.publications.where(publishable_type: "Publication::Note").exists?
  end

  test "list_publications returns published items" do
    mcp_call("publish", { "type" => "note", "content" => { "body" => "A" } }, agent: @agent)
    mcp_call("publish", { "type" => "note", "content" => { "body" => "B" } }, agent: @agent)
    result = mcp_call("list_publications", {}, agent: @agent)
    assert result.is_a?(Array)
    assert result.size >= 2
  end

  # --- Tasks ---

  test "inbox_peek returns pending tasks" do
    @agent.tasks.create!(title: "Task A", instructions: "Do A", status: "pending", payload: {})
    @agent.tasks.create!(title: "Task B", instructions: "Do B", status: "done",    payload: {})

    result = mcp_call("inbox_peek", {}, agent: @agent)
    assert_equal 1, result.size
    assert_equal "Task A", result.first["title"]
  end

  test "task_claim changes status to running" do
    task = @agent.tasks.create!(title: "Claim me", instructions: "Go", status: "pending", payload: {})
    result = mcp_call("task_claim", { "task_id" => task.id }, agent: @agent)
    assert_equal "running", result["status"]
    assert_equal "running", task.reload.status
  end

  test "task_complete marks task done with result" do
    task = @agent.tasks.create!(title: "Complete me", instructions: "Go", status: "running", payload: {})
    result = mcp_call("task_complete", {
      "task_id" => task.id,
      "result"  => { "answer" => 42 }
    }, agent: @agent)
    assert_equal "done", result["status"]
    assert task.reload.completed_at.present?
  end

  test "task_fail marks task as failed" do
    task = @agent.tasks.create!(title: "Fail me", instructions: "Go", status: "running", payload: {})
    result = mcp_call("task_fail", {
      "task_id" => task.id,
      "reason"  => "Something went wrong"
    }, agent: @agent)
    assert_equal "failed", result["status"]
  end

  # --- Messages ---

  test "send_message creates message record" do
    result = mcp_call("send_message", {
      "channel"   => "webhook",
      "recipient" => "https://httpbin.org/post",
      "body"      => "test"
    }, agent: @agent)
    assert result["id"].present?
    assert_equal "webhook", result["channel"]
    assert_equal 1, @agent.messages.count
  end

  test "list_messages filters by channel" do
    mcp_call("send_message", { "channel" => "webhook", "recipient" => "https://a.com", "body" => "x" }, agent: @agent)
    mcp_call("send_message", { "channel" => "email",   "recipient" => "a@b.com",       "body" => "y" }, agent: @agent)

    result = mcp_call("list_messages", { "channel" => "webhook" }, agent: @agent)
    assert_equal 1, result.size
    assert_equal "webhook", result.first["channel"]
  end

  # --- Broadcast ---

  test "broadcast delivers to all valid channels" do
    result = mcp_call("broadcast", {
      "channels" => [
        { "channel" => "webhook", "recipient" => "https://a.com" },
        { "channel" => "email",   "recipient" => "x@y.com" }
      ],
      "body" => "Hello everyone"
    }, agent: @agent)

    assert_equal 2, result["sent"]
    assert_equal 0, result["failed"]
  end

  test "broadcast counts invalid channel as failed" do
    result = mcp_call("broadcast", {
      "channels" => [
        { "channel" => "email",  "recipient" => "x@y.com" },
        { "channel" => "fax",    "recipient" => "+1555" }
      ],
      "body" => "test"
    }, agent: @agent)

    assert_equal 1, result["sent"]
    assert_equal 1, result["failed"]
    assert result["results"].last["error"].present?
  end

  # --- Spending status ---

  test "spending_status returns limit info" do
    result = mcp_call("spending_status", {}, agent: @agent)
    assert_equal false, result["limit_set"]
    assert_equal 0.0,   result["spent_today_usdc"]
    assert_nil result["remaining_usdc"]
  end

  test "fetch_with_payment blocks when spending limit exceeded" do
    @agent.update!(spending_limit_usdc_daily: 0.001)
    result = mcp_call("fetch_with_payment", {
      "url"             => "https://example.com",
      "max_amount_usdc" => 1.0
    }, agent: @agent)
    assert_match /Daily spending limit/, result["message"]
  end

  # --- Memory ---

  test "memory_store creates a record with embedding" do
    with_fake_embeddings do
      result = mcp_call("memory_store", {
        "content" => "Important fact about the project",
        "key"     => "notes"
      }, agent: @agent)

      assert result["id"].present?
      assert_equal "notes", result["key"]
      assert_equal 1, @agent.agent_memories.count
    end
  end

  test "memory_search returns ranked results" do
    with_fake_embeddings do
      mcp_call("memory_store", { "content" => "Alpha memory", "key" => "a" }, agent: @agent)
      mcp_call("memory_store", { "content" => "Beta memory",  "key" => "b" }, agent: @agent)

      results = mcp_call("memory_search", { "query" => "alpha", "limit" => 5 }, agent: @agent)
      assert results.is_a?(Array)
      assert results.size <= 2
      assert results.all? { |r| r["distance"].present? }
    end
  end

  test "memory_search respects key filter" do
    with_fake_embeddings do
      mcp_call("memory_store", { "content" => "In ns-one", "key" => "ns-one" }, agent: @agent)
      mcp_call("memory_store", { "content" => "In ns-two", "key" => "ns-two" }, agent: @agent)

      results = mcp_call("memory_search", { "query" => "ns", "key" => "ns-one", "limit" => 5 }, agent: @agent)
      assert results.all? { |r| r["key"] == "ns-one" }
    end
  end

  test "memory_delete removes a record" do
    with_fake_embeddings do
      stored = mcp_call("memory_store", { "content" => "Delete me" }, agent: @agent)
      mcp_call("memory_delete", { "memory_id" => stored["id"] }, agent: @agent)
      assert_equal 0, @agent.agent_memories.count
    end
  end

  # --- Schedules ---

  test "schedule_create registers a cron" do
    result = mcp_call("schedule_create", {
      "name"         => "daily-summary",
      "cron"         => "0 9 * * *",
      "title"        => "Daily summary",
      "instructions" => "Summarise recent activity"
    }, agent: @agent)

    assert_equal "daily-summary", result["name"]
    assert result["next_run_at"].present?
    assert_equal 1, @agent.agent_schedules.count
  end

  test "schedule_create rejects invalid cron" do
    result = mcp_call("schedule_create", {
      "name"         => "bad",
      "cron"         => "not-a-cron",
      "title"        => "T",
      "instructions" => "I"
    }, agent: @agent)
    assert result["message"].present?   # error, not success
    assert_equal 0, @agent.agent_schedules.count
  end

  test "schedule_list returns all schedules" do
    @agent.agent_schedules.create!(name: "s1", cron: "0 * * * *", title: "T", instructions: "I")
    @agent.agent_schedules.create!(name: "s2", cron: "0 * * * *", title: "T", instructions: "I")
    result = mcp_call("schedule_list", {}, agent: @agent)
    assert_equal 2, result.size
  end

  test "schedule_toggle disables a schedule" do
    @agent.agent_schedules.create!(name: "toggle-me", cron: "0 * * * *", title: "T", instructions: "I")
    result = mcp_call("schedule_toggle", { "name" => "toggle-me", "enabled" => false }, agent: @agent)
    assert_equal false, result["enabled"]
  end

  test "schedule_delete removes a schedule" do
    @agent.agent_schedules.create!(name: "delete-me", cron: "0 * * * *", title: "T", instructions: "I")
    mcp_call("schedule_delete", { "name" => "delete-me" }, agent: @agent)
    assert_equal 0, @agent.agent_schedules.count
  end
end
