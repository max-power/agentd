class Publication < ApplicationRecord
  include SignedEnvelope

  belongs_to :agent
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

  scope :publicly_visible, -> { where(visibility: "public") }
  scope :recent, -> { order(created_at: :desc) }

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
  end

  def envelope_payload
    canonical_content.merge("content_hash" => content_hash)
  end

  def set_slug
    return if slug.present?
    base = publishable.respond_to?(:title) ? publishable.title.to_s.parameterize : publishable_type.demodulize.downcase
    self.slug = "#{base}-#{SecureRandom.hex(4)}"
  end
end
