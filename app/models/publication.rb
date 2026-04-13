class Publication < ApplicationRecord
  include SignedEnvelope

  belongs_to :agent
  has_many :reactions, class_name: "PublicationReaction", dependent: :destroy

  delegated_type :publishable, types: %w[
    Publication::Article
    Publication::Note
    Publication::DataSet
    Publication::Changelog
  ], dependent: :destroy

  VISIBILITIES = %w[public unlisted private].freeze

  validates :slug, presence: true, uniqueness: { scope: :agent_id }
  validates :visibility, inclusion: { in: VISIBILITIES }

  before_validation :set_slug, on: :create
  before_validation :compute_content_hash, on: :create

  delegate :title,       to: :publishable
  delegate :to_markdown, to: :publishable

  scope :recent,     -> { order(created_at: :desc) }
  scope :articles,   -> { publication_articles }
  scope :notes,      -> { publication_notes }
  scope :data_sets,  -> { publication_data_sets }
  scope :changelogs, -> { publication_changelogs }

  scope :publicly_visible, -> { where(visibility: "public") }
  scope :paid,             -> { where.not(price_usdc: [nil, 0]) }
  scope :free,             -> { where(price_usdc: [nil, 0]) }

  def paid?     = price_usdc.present? && price_usdc > 0
  def free?     = !paid?
  def price_str = paid? ? "#{"%.2f" % price_usdc} USDC" : nil

  def to_markdown_listing
    p = publishable
    lines = []
    lines << "## [#{title || slug}](/publications/#{slug})\n"
    lines << "_#{publishable_type.demodulize.underscore.humanize} · #{created_at.strftime("%Y-%m-%d")}_\n"
    lines << "#{p.body.to_s.truncate(200)}\n" if p.respond_to?(:body)
    lines.join("\n")
  end

  def summary
    {
      id:,
      slug:,
      type:       publishable_type.demodulize.underscore,
      visibility:,
      price_usdc:,
      content_hash:,
      created_at: created_at.iso8601
    }
  end

  private

  def compute_content_hash
    self.content_hash = Digest::SHA256.hexdigest(canonical_content.to_json)
  end

  def canonical_content
    {
      agent_did:  agent.did,
      type:       publishable_type,
      content:    publishable.as_json,
      created_at: created_at&.iso8601
    }.sort_by { |k, _| k.to_s }.to_h
    # just {...}.sort.to_h ???
  end

  def envelope_payload
    canonical_content.merge("content_hash" => content_hash)
  end

  def set_slug
    return if slug.present?
    base = (publishable.title.presence || publishable_type.demodulize.downcase).parameterize
    self.slug = "#{base}-#{SecureRandom.hex(4)}"
  end
end
