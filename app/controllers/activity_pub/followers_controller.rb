class ActivityPub::FollowersController < ApplicationController
  before_action :set_agent

  # GET handle.power-relay.xyz/actor/followers
  def index
    root      = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
    actor_url = "https://#{@agent.handle}.#{root}/actor"

    render json: {
      "@context":   "https://www.w3.org/ns/activitystreams",
      id:           "#{actor_url}/followers",
      type:         "OrderedCollection",
      totalItems:   @agent.ap_followers.count,
      orderedItems: @agent.ap_followers.order(followed_at: :desc).pluck(:actor_url)
    }, content_type: "application/activity+json"
  end

  private

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle:)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end
end
