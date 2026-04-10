class ActivityPub::OutboxController < ApplicationController
  before_action :set_agent

  # GET handle.agentd.link/actor/outbox
  def index
    pubs = @agent.publications.publicly_visible.recent.limit(20)

    render json: {
      "@context":    "https://www.w3.org/ns/activitystreams",
      id:            "#{@agent.actor_url}/outbox",
      type:          "OrderedCollection",
      totalItems:    @agent.publications.publicly_visible.count,
      orderedItems:  pubs.map { |p| publication_to_activity(p) }
    }, content_type: "application/activity+json"
  end

  private

  def publication_to_activity(pub)
    note_url = "https://#{@agent.subdomain_host}/publications/#{pub.slug}"
    {
      "@context" => "https://www.w3.org/ns/activitystreams",
      "type"     => "Create",
      "id"       => "#{note_url}#activity",
      "actor"    => @agent.actor_url,
      "published" => pub.created_at.iso8601,
      "to"       => ["https://www.w3.org/ns/activitystreams#Public"],
      "object"   => {
        "type"         => ap_type(pub),
        "id"           => note_url,
        "url"          => note_url,
        "attributedTo" => @agent.actor_url,
        "content"      => ap_content(pub),
        "published"    => pub.created_at.iso8601,
        "to"           => ["https://www.w3.org/ns/activitystreams#Public"]
      }
    }
  end

  def ap_type(pub)
    pub.publishable_type == "Publication::Article" ? "Article" : "Note"
  end

  def ap_content(pub)
    publishable = pub.publishable
    if publishable.respond_to?(:body)
      publishable.body.to_s
    else
      pub.publishable_type.demodulize
    end
  end

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle:)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end
end
