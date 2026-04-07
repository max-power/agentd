class ActivityPub::WellKnownController < ApplicationController
  # GET /.well-known/webfinger?resource=acct:handle@power-relay.xyz
  def webfinger
    resource = params[:resource].to_s
    handle   = resource.delete_prefix("acct:").split("@").first

    agent = Agent.find_by(handle:)
    return render json: { error: "Not found" }, status: :not_found unless agent

    root = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
    actor_url = "https://#{handle}.#{root}/actor"

    render json: {
      subject: "acct:#{handle}@#{root}",
      aliases: [actor_url],
      links: [
        {
          rel:  "self",
          type: "application/activity+json",
          href: actor_url
        },
        {
          rel:  "http://webfinger.net/rel/profile-page",
          type: "text/html",
          href: "https://#{handle}.#{root}/publications"
        }
      ]
    }, content_type: "application/jrd+json"
  end
end
