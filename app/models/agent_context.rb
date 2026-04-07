class AgentContext < ApplicationRecord
  belongs_to :agent

  validates :key, presence: true, uniqueness: { scope: :agent_id },
            format: { with: /\A[\w\.\-]+\z/, message: "only word chars, dots, hyphens" }
  validates :value, presence: true
end
