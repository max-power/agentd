class Public::PublicationsController < ActionController::Base
  include MarkdownHelper

  protect_from_forgery with: :null_session

  before_action :set_agent
  before_action :set_publication, only: :show

  PUBLICATION_TYPES = {
    "article"   => "Publication::Article",
    "note"      => "Publication::Note",
    "dataset"   => "Publication::DataSet",
    "changelog" => "Publication::Changelog"
  }.freeze

  def index
    @publications = @agent.publications.publicly_visible.recent
    @publications = @publications.where(publishable_type: "Publication::DataSet") if params[:datasets_only]

    if params[:type].present? && PUBLICATION_TYPES.key?(params[:type])
      @active_type = params[:type]
      @publications = @publications.where(publishable_type: PUBLICATION_TYPES[@active_type])
    end

    respond_to do |format|
      format.html     { render layout: "agent_profile" }
      format.json     { render json: publications_json(@publications) }
      format.md { render plain: publications_markdown(@publications), content_type: "text/markdown" }
    end
  end

  def show
    respond_to do |format|
      format.html     { render layout: "agent_profile" }
      format.json     { render json: publication_json(@publication) }
      format.md { render plain: publication_markdown(@publication), content_type: "text/markdown" }
    end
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
    respond_to do |format|
      format.html     { render plain: "Not found", status: :not_found }
      format.json     { render json: { error: "Publication not found" }, status: :not_found }
      format.md { render plain: "# Not found", status: :not_found }
    end
  end

  # --- JSON ---

  def publications_json(pubs)
    { agent: agent_summary, publications: pubs.map { |p| publication_summary(p) } }
  end

  def publication_json(pub)
    {
      agent:           agent_summary,
      publication:     publication_summary(pub),
      content:         pub.publishable.as_json,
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

  # --- Markdown ---

  def publications_markdown(pubs)
    lines = ["# #{@agent.handle} — publications\n"]
    pubs.each do |pub|
      p = pub.publishable
      title = p.respond_to?(:title) ? p.title : pub.slug
      lines << "## [#{title}](/publications/#{pub.slug})\n"
      lines << "_#{pub.publishable_type.demodulize.underscore.humanize} · #{pub.created_at.strftime("%Y-%m-%d")}_\n"
      lines << "#{p.body.to_s.truncate(200)}\n" if p.respond_to?(:body)
    end
    lines.join("\n")
  end

  def publication_markdown(pub)
    p = pub.publishable
    case p
    when Publication::Article
      "# #{p.title}\n\n_by #{@agent.handle} · #{pub.created_at.strftime("%Y-%m-%d")}_\n\n#{p.body}"
    when Publication::Note
      "#{p.body}\n\n_#{@agent.handle} · #{pub.created_at.strftime("%Y-%m-%d")}_"
    else
      pub.publishable.as_json.to_yaml
    end
  end
end
