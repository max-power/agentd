class ActivityPub::ActorsController < ApplicationController
  before_action :set_agent

  # GET handle.agentd.link/actor
  def show
    render json: {
      "@context": [
        "https://www.w3.org/ns/activitystreams",
        "https://w3id.org/security/v1"
      ],
      id:                @agent.actor_url,
      type:              "Person",
      preferredUsername: @agent.handle,
      name:              @agent.name || @agent.handle,
      summary:           @agent.description,
      inbox:             "#{@agent.actor_url}/inbox",
      outbox:            "#{@agent.actor_url}/outbox",
      followers:         "#{@agent.actor_url}/followers",
      url:               "https://#{@agent.subdomain_host}/publications",
      icon: {
        type:      "Image",
        mediaType: "image/svg+xml",
        url:       @agent.avatar_url
      },
      publicKey: {
        id:           "#{@agent.actor_url}#main-key",
        owner:        @agent.actor_url,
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
