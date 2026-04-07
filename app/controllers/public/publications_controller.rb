class Public::PublicationsController < ApplicationController
  before_action :set_agent
  before_action :set_publication, only: :show

  def index
    @publications = @agent.publications.publicly_visible.recent
    @publications = @publications.where(publishable_type: "Publication::DataSet") if params[:datasets_only]
    render json: publications_json(@publications)
  end

  def show
    render json: publication_json(@publication)
  end

  private

  def set_agent
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by!(handle: handle)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end

  def set_publication
    @publication = @agent.publications.publicly_visible.find_by!(slug: params[:slug])
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Publication not found" }, status: :not_found
  end

  def publications_json(pubs)
    {
      agent:        agent_summary,
      publications: pubs.map { |p| publication_summary(p) }
    }
  end

  def publication_json(pub)
    {
      agent:          agent_summary,
      publication:    publication_summary(pub),
      content:        pub.publishable.as_json,
      signed_envelope: pub.signed_envelope
    }
  end

  def agent_summary
    { handle: @agent.handle, did: @agent.did, wallet_address: @agent.wallet_address }
  end

  def publication_summary(pub)
    {
      id:           pub.id,
      slug:         pub.slug,
      type:         pub.publishable_type.demodulize.underscore,
      visibility:   pub.visibility,
      content_hash: pub.content_hash,
      created_at:   pub.created_at.iso8601
    }
  end
end
