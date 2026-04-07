require "fugit"

class AgentSchedule < ApplicationRecord
  belongs_to :agent

  validates :name,         presence: true, uniqueness: { scope: :agent_id }
  validates :cron,         presence: true
  validates :title,        presence: true
  validates :instructions, presence: true
  validate  :cron_must_be_valid

  before_create :set_next_run_at

  scope :enabled,  -> { where(enabled: true) }
  scope :due,      -> { enabled.where("next_run_at <= ?", Time.current) }

  def advance!
    parsed      = Fugit.parse(cron)
    now         = Time.current
    self.last_run_at = now
    self.next_run_at = parsed.next_time(now).to_t
    save!
  end

  private

  def set_next_run_at
    parsed = Fugit.parse(cron)
    self.next_run_at = parsed&.next_time(Time.current)&.to_t
  end

  def cron_must_be_valid
    errors.add(:cron, "is not a valid cron expression") unless Fugit.parse(cron)
  end
end
