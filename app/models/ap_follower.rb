class ApFollower < ApplicationRecord
  belongs_to :agent

  validates :actor_url, presence: true, uniqueness: { scope: :agent_id }
  validates :inbox_url, presence: true
end
