class AgentSessionKey < ApplicationRecord
  belongs_to :agent

  before_create :generate_token

  DEFAULT_TTL_HOURS = 24

  scope :recent, -> { order(created_at: :desc) }
  scope :active, -> {
    where(revoked_at: nil)
      .where("expires_at > ?", Time.current)
  }

  def active?
    revoked_at.nil? && expires_at > Time.current
  end

  def revoke!
    touch(:revoked_at)
  end

  def touch_used!
    update_columns(last_used_at: Time.current)
  end

  def spending_cap_exceeded?(additional_usdc)
    return false if spending_cap_usdc.nil?
    spent_usdc.to_f + additional_usdc > spending_cap_usdc.to_f
  end

  def record_spend!(usdc_amount)
    increment!(:spent_usdc, usdc_amount)
  end

  private

  def generate_token
    self.token      = SecureRandom.hex(32)
    self.expires_at ||= DEFAULT_TTL_HOURS.hours.from_now
  end
end
