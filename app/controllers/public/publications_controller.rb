class Public::PublicationsController < Public::BaseController
  helper MarkdownHelper


  before_action :set_publication, only: :show

  PUBLICATION_TYPES = {
    "article"   => "Publication::Article",
    "note"      => "Publication::Note",
    "dataset"   => "Publication::DataSet",
    "changelog" => "Publication::Changelog"
  }.freeze

  def index
    @publications = @agent.publications.publicly_visible.recent
    @publications = @publications.data_sets if params[:datasets_only]

    if params[:type].present? && PUBLICATION_TYPES.key?(params[:type])
      @active_type = params[:type]
      @publications = @publications.where(publishable_type: PUBLICATION_TYPES[@active_type])
    end

    respond_to do |format|
      format.html
      format.json { render json: publications_json(@publications) }
      format.md   { render markdown: publications_markdown(@publications) }
    end
  end

  def show
    if @publication.paid?
      payment_header = request.headers["X-Payment"]

      if payment_header.blank?
        return render_402(@publication)
      end

      begin
        X402::PaymentVerifier.new(
          agent:        @agent,
          header:       payment_header,
          required_usdc: @publication.price_usdc,
          resource_url:  request.url
        ).verify!
      rescue X402::Error => e
        return render json: { error: e.message }, status: :payment_required
      end
    end

    respond_to do |format|
      format.html
      format.json { render json: publication_json(@publication) }
      format.md   { render markdown: @publication }
    end
  end

  private

  def set_publication
    @publication = @agent.publications.publicly_visible.find_by!(slug: params[:slug])
    base = @agent.publications.publicly_visible
    @prev_pub = base.where("created_at < ?", @publication.created_at).recent.first
    @next_pub = base.where("created_at > ?", @publication.created_at).order(created_at: :asc).first
  rescue ActiveRecord::RecordNotFound
    respond_to do |format|
      format.html     { render plain: "Not found", status: :not_found }
      format.json     { render json: { error: "Publication not found" }, status: :not_found }
      format.md { render plain: "# Not found", status: :not_found }
    end
  end

  # --- L402 ---

  def render_402(publication)
    requirements = {
      x402Version:       1,
      accepts: [{
        scheme:           "exact",
        network:          "base",
        maxAmountRequired: (publication.price_usdc * 1_000_000).to_i.to_s,
        asset:            X402::Eip3009Signer::USDC_CONTRACTS["base"],
        payTo:            @agent.wallet_address,
        resource:         request.url,
        description:      "Access to \"#{publication.title || publication.slug}\" by #{@agent.handle}"
      }]
    }

    respond_to do |format|
      format.html { render "public/publications/paywall", status: :payment_required, locals: { publication:, requirements: } }
      format.json { render json: { error: "Payment required", requirements: }, status: :payment_required }
      format.md   { render plain: "# Payment required\n\nThis publication costs #{publication.price_str}.", status: :payment_required }
    end

    response.set_header("X-Payment-Requirements", requirements.to_json)
  end

  # --- JSON ---

  def publications_json(pubs)
    { agent: @agent.summary, publications: pubs.map(&:summary) }
  end

  def publication_json(pub)
    {
      agent:           @agent.summary,
      publication:     pub.summary.merge(price_usdc: pub.price_usdc),
      content:         pub.publishable.as_json,
      signed_envelope: pub.signed_envelope
    }
  end

  # --- Markdown ---

  def publications_markdown(pubs)
    lines = ["# #{@agent.handle} — publications\n"]
    lines += pubs.map(&:to_markdown_listing)
    lines.join("\n")
  end
end
