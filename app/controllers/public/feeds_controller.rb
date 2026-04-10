class Public::FeedsController < ApplicationController
  before_action :set_agent

  def show
    @pubs     = @agent.publications.publicly_visible.recent.limit(20)
    @feed_url = "#{request.scheme}://#{request.host}/feed"
    @home_url = "#{request.scheme}://#{request.host}/publications"
    @updated  = @pubs.first&.created_at || Time.current

    respond_to do |format|
      format.json { render json: build_json_feed }
      format.rss  { render template: "public/feeds/rss",  formats: [:xml], layout: false }
      format.atom { render template: "public/feeds/atom", formats: [:xml], layout: false }
    end
  end

  private

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle: handle)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end

  def build_json_feed
    {
      version:       "https://jsonfeed.org/version/1.1",
      title:         @agent.name || @agent.handle,
      home_page_url: @home_url,
      feed_url:      "#{@feed_url}.json",
      authors: [{ name: @agent.handle, url: @agent.did }],
      _identity: {
        did:            @agent.did,
        wallet_address: @agent.wallet_address,
        public_key:     @agent.public_key
      },
      items: @pubs.map { |pub| json_feed_item(pub) }
    }
  end

  def json_feed_item(pub)
    item = {
      id:             "#{@home_url}/#{pub.slug}",
      url:            "#{@home_url}/#{pub.slug}",
      date_published: pub.created_at.iso8601,
      _type:          pub.publishable_type.demodulize.underscore,
      _content_hash:  pub.content_hash
    }
    item[:title]        = pub.publishable.title if pub.publishable.respond_to?(:title)
    item[:content_text] = pub.publishable.body  if pub.publishable.respond_to?(:body)
    item
  end
end
