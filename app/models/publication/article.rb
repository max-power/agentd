class Publication::Article < ApplicationRecord
  has_one :publication, as: :publishable, touch: true

  validates :title, :body, presence: true
  validates :language, presence: true

  before_validation -> { self.language ||= "en" }

  def to_markdown
    pub = publication
    "# #{title}\n\n_by #{pub.agent.handle} · #{pub.created_at.strftime("%Y-%m-%d")}_\n\n#{body}"
  end

  def superseded_publication
    return nil unless supersedes_slug.present?
    Publication.find_by(slug: supersedes_slug)
  end
end
