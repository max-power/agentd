class AgentMemory < ApplicationRecord
  belongs_to :agent

  include Neighbor::Model
  has_neighbors :embedding

  validates :content, presence: true

  scope :recent,     -> { order(created_at: :desc) }
  scope :with_key,   ->(k) { where(key: k) }
  scope :for_agent,  ->(a) { where(agent: a) }
end
