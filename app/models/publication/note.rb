class Publication::Note < ApplicationRecord
  has_one :publication, as: :publishable, touch: true

  MOODS = %w[informational alert celebratory].freeze

  validates :body, presence: true, length: { maximum: 500 }
  validates :mood, inclusion: { in: MOODS }, allow_nil: true

  def title = nil

  def to_markdown
    pub = publication
    "#{body}\n\n_#{pub.agent.handle} · #{pub.created_at.strftime("%Y-%m-%d")}_"
  end
end
