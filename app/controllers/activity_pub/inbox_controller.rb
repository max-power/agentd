class ActivityPub::InboxController < ApplicationController
  before_action :set_agent

  # POST handle.power-relay.xyz/actor/inbox
  def create
    body     = request.body.read
    activity = JSON.parse(body)

    # Verify HTTP Signature in production; skip in dev/test for easier testing
    unless Rails.env.development? || Rails.env.test?
      verified = ActivityPub::SignatureVerifier.new(request).verify!
      return render json: { error: "Invalid signature" }, status: :unauthorized unless verified
    end

    case activity["type"]
    when "Follow"   then handle_follow(activity)
    when "Undo"     then handle_undo(activity)
    when "Create"   then handle_create(activity)
    when "Delete"   then handle_delete(activity)
    end

    head :accepted
  rescue JSON::ParserError
    render json: { error: "Invalid JSON" }, status: :bad_request
  end

  private

  def handle_follow(activity)
    actor_url = activity["actor"]
    return unless actor_url

    actor    = fetch_actor(actor_url)
    inbox_url = actor.dig("inbox") || actor_url.sub(%r{/[^/]+$}, "/inbox")

    @agent.ap_followers.find_or_create_by!(actor_url:) do |f|
      f.inbox_url  = inbox_url
      f.followed_at = Time.current
    end

    # Send Accept
    accept = build_accept(activity, actor_url)
    ActivityPub::DeliverJob.perform_later(@agent.id, accept.to_json, inbox_url)

    Rails.event.notify("agent.ap.followed",
      agent_id:  @agent.id,
      actor_url:,
      inbox_url:)
  end

  def handle_undo(activity)
    return unless activity.dig("object", "type") == "Follow"
    actor_url = activity["actor"]
    @agent.ap_followers.find_by(actor_url:)&.destroy
  end

  def handle_create(activity)
    obj = activity["object"]
    return unless obj.is_a?(Hash)

    @agent.messages.create!(
      channel:     "activitypub",
      direction:   "inbound",
      recipient:   @agent.handle,
      subject:     obj["summary"],
      body:        ActionView::Base.full_sanitizer.sanitize(obj["content"].to_s),
      external_id: obj["id"],
      metadata:    { actor: activity["actor"], type: obj["type"], url: obj["url"] }
    )

    Rails.event.notify("agent.message.received",
      agent_id:   @agent.id,
      channel:    "activitypub")
  end

  def handle_delete(activity)
    obj_id = activity["object"].is_a?(String) ? activity["object"] : activity.dig("object", "id")
    @agent.messages.find_by(external_id: obj_id)&.destroy
  end

  def fetch_actor(actor_url)
    response = Faraday.get(actor_url, {}, "Accept" => "application/activity+json")
    JSON.parse(response.body)
  rescue
    {}
  end

  def build_accept(follow_activity, follower_actor_url)
    root      = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
    actor_url = "https://#{@agent.handle}.#{root}/actor"

    {
      "@context" => "https://www.w3.org/ns/activitystreams",
      "type"     => "Accept",
      "id"       => "#{actor_url}#accept-#{SecureRandom.hex(8)}",
      "actor"    => actor_url,
      "object"   => follow_activity
    }
  end

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle:)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end
end
