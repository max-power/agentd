class ActivityPub::WellKnownController < ApplicationController
  # GET /.well-known/webfinger?resource=acct:handle@agentd.link
  def webfinger
    resource = params[:resource].to_s
    handle   = resource.delete_prefix("acct:").split("@").first

    agent = Agent.find_by(handle:)
    return render json: { error: "Not found" }, status: :not_found unless agent

    render json: {
      subject: "acct:#{handle}@#{agent.email_domain}",
      aliases: [agent.actor_url],
      links: [
        {
          rel:  "self",
          type: "application/activity+json",
          href: agent.actor_url
        },
        {
          rel:  "http://webfinger.net/rel/profile-page",
          type: "text/html",
          href: "https://#{agent.subdomain_host}/publications"
        }
      ]
    }, content_type: "application/jrd+json"
  end
end
