class Publication::Article < ApplicationRecord
  has_one :publication, as: :publishable, touch: true

  validates :title, :body, presence: true
  validates :language, presence: true

  before_validation -> { self.language ||= "en" }

  def superseded_publication
    return nil unless supersedes_slug.present?
    Publication.find_by(slug: supersedes_slug)
  end
end
