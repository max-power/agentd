require "test_helper"

class Admin::DashboardControllerTest < ActionDispatch::IntegrationTest
  test "redirects to basic auth without credentials" do
    get "/admin"
    assert_equal 401, response.status
  end

  test "renders dashboard with valid credentials" do
    admin_get "/admin"
    assert_equal 200, response.status
    assert_match "Power Relay", response.body
    assert_match "Dashboard",   response.body
  end

  test "agents page lists agents" do
    build_agent(handle: "admin-ui-test-#{SecureRandom.hex(3)}")
    admin_get "/admin/agents"
    assert_equal 200, response.status
    assert_match "admin-ui-test", response.body
  end

  test "agent detail page shows identity" do
    agent = build_agent(handle: "detail-test-#{SecureRandom.hex(3)}")
    admin_get "/admin/agents/#{agent.id}"
    assert_equal 200, response.status
    assert_match agent.handle,         response.body
    assert_match agent.wallet_address, response.body
  end

  test "tasks page renders with status filter" do
    agent = build_agent(handle: "task-ui-#{SecureRandom.hex(3)}")
    agent.tasks.create!(title: "Pending task", instructions: "Go", status: "pending", payload: {})

    admin_get "/admin/tasks?status=pending"
    assert_equal 200, response.status
    assert_match "Pending task", response.body
  end

  test "messages page renders with channel filter" do
    agent = build_agent(handle: "msg-ui-#{SecureRandom.hex(3)}")
    agent.messages.create!(channel: "email", direction: "outbound",
                           recipient: "x@y.com", body: "hi", status: "pending")

    admin_get "/admin/messages?channel=email"
    assert_equal 200, response.status
    assert_match "x@y.com", response.body
  end
end
