class ActivityPub::ActorsController < ApplicationController
  before_action :set_agent

  # GET handle.power-relay.xyz/actor
  def show
    root      = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
    actor_url = "https://#{@agent.handle}.#{root}/actor"

    render json: {
      "@context": [
        "https://www.w3.org/ns/activitystreams",
        "https://w3id.org/security/v1"
      ],
      id:                actor_url,
      type:              "Person",
      preferredUsername: @agent.handle,
      name:              @agent.name || @agent.handle,
      summary:           @agent.metadata&.dig("description"),
      inbox:             "#{actor_url}/inbox",
      outbox:            "#{actor_url}/outbox",
      followers:         "#{actor_url}/followers",
      url:               "https://#{@agent.handle}.#{root}/publications",
      icon: {
        type:      "Image",
        mediaType: "image/svg+xml",
        url:       @agent.avatar_url
      },
      publicKey: {
        id:           "#{actor_url}#main-key",
        owner:        actor_url,
        publicKeyPem: @agent.rsa_public_key
      }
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
