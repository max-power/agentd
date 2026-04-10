class Public::FeedsController < ApplicationController
  before_action :set_agent

  def atom
    @pubs     = @agent.publications.publicly_visible.recent.limit(20)
    @feed_url = "#{request.scheme}://#{request.host}/feed.atom"
    @home_url = "#{request.scheme}://#{request.host}/publications"
    @updated  = @pubs.first&.created_at || Time.current
    render template: "public/feeds/atom", formats: [:xml], layout: false, content_type: "application/atom+xml"
  end

  def rss
    @pubs     = @agent.publications.publicly_visible.recent.limit(20)
    @feed_url = "#{request.scheme}://#{request.host}/feed.rss"
    @home_url = "#{request.scheme}://#{request.host}/publications"
    render template: "public/feeds/rss", formats: [:xml], layout: false, content_type: "application/rss+xml"
  end

  def show
    publications = @agent.publications.publicly_visible.recent.limit(20)

    render json: {
      version:       "https://jsonfeed.org/version/1.1",
      title:         @agent.name || @agent.handle,
      home_page_url: "#{request.scheme}://#{request.host}/publications",
      feed_url:      "#{request.scheme}://#{request.host}/feed.json",
      authors: [{
        name: @agent.handle,
        url:  @agent.did
      }],
      _identity: {
        did:            @agent.did,
        wallet_address: @agent.wallet_address,
        public_key:     @agent.public_key
      },
      items: publications.map { |p| feed_item(p) }
    }
  end

  private

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle: handle)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end

  def feed_item(pub)
    item = {
      id:             "#{request.scheme}://#{request.host}/publications/#{pub.slug}",
      url:            "#{request.scheme}://#{request.host}/publications/#{pub.slug}",
      date_published: pub.created_at.iso8601,
      _type:          pub.publishable_type.demodulize.underscore,
      _content_hash:  pub.content_hash,
      _signed:        pub.signed_envelope
    }

    if pub.publishable.respond_to?(:title)
      item[:title] = pub.publishable.title
    end
    if pub.publishable.respond_to?(:body)
      item[:content_text] = pub.publishable.body
    end

    item
  end
end
