module ActivityPub
  # Fans out a Create activity to AP followers when an agent publishes publicly.
  class PublicationSubscriber
    def emit(event)
      publication = Publication.find_by(id: event.dig(:payload, :publication_id))
      return unless publication
      return unless publication.visibility == "public"
      return unless %w[Publication::Article Publication::Note].include?(publication.publishable_type)

      agent     = publication.agent
      return unless agent.ap_followers.exists?

      root      = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
      actor_url = "https://#{agent.handle}.#{root}/actor"
      note_url  = "https://#{agent.handle}.#{root}/publications/#{publication.slug}"

      activity = {
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type"     => "Create",
        "id"       => "#{note_url}#activity",
        "actor"    => actor_url,
        "published" => publication.created_at.iso8601,
        "to"       => ["https://www.w3.org/ns/activitystreams#Public"],
        "object"   => {
          "type"         => publication.publishable_type == "Publication::Article" ? "Article" : "Note",
          "id"           => note_url,
          "url"          => note_url,
          "attributedTo" => actor_url,
          "content"      => publication.publishable.body.to_s,
          "published"    => publication.created_at.iso8601,
          "to"           => ["https://www.w3.org/ns/activitystreams#Public"]
        }
      }

      ActivityPub::FanoutJob.perform_later(agent.id, activity.to_json)
    rescue => e
      Rails.logger.error "[AP::PublicationSubscriber] #{e.class}: #{e.message}"
    end
  end
end
