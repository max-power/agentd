class Publication::DataSet < ApplicationRecord
  has_one :publication, as: :publishable, touch: true

  FORMATS = %w[json csv geojson].freeze

  validates :title, :data, presence: true
  validates :format, inclusion: { in: FORMATS }

  before_validation -> { self.format ||= "json" }

  def to_markdown
    "# #{title}\n\n_dataset · #{format&.upcase}_\n\n```json\n#{JSON.pretty_generate(data)}\n```"
  end
end
