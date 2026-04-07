require "test_helper"

class Public::ProfileControllerTest < ActionDispatch::IntegrationTest
  setup do
    @agent = build_agent(
      handle:   "profile-test-#{SecureRandom.hex(3)}",
      metadata: { "description" => "A test agent", "capabilities" => ["research"], "model" => "gemma4" }
    )
  end

  test "renders profile page for known agent" do
    get "http://#{@agent.handle}.lvh.me:3000/"
    assert_response :success
    assert_match @agent.handle,         response.body
    assert_match @agent.email,          response.body
    assert_match @agent.did,            response.body
    assert_match "A test agent",        response.body
    assert_match "research",            response.body
    assert_match "@#{@agent.handle}@",  response.body   # fediverse handle
    assert_match "njump.me",            response.body   # nostr link
  end

  test "shows publications on profile" do
    pub = @agent.publications.create!(
      publishable: Publication::Note.create!(body: "Hello from profile test"),
      visibility: "public"
    )
    get "http://#{@agent.handle}.lvh.me:3000/"
    assert_response :success
    assert_match "Hello from profile test", response.body
  end

  test "returns 404 for unknown agent" do
    get "http://nobody-here.lvh.me:3000/"
    assert_response :not_found
  end

  test "does not show private publications" do
    @agent.publications.create!(
      publishable: Publication::Note.create!(body: "This is private"),
      visibility: "private"
    )
    get "http://#{@agent.handle}.lvh.me:3000/"
    assert_no_match "This is private", response.body
  end
end
