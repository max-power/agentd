class Message < ApplicationRecord
  include SignedEnvelope

  belongs_to :agent

  CHANNELS   = %w[email telegram signal whatsapp webhook mcp nostr activitypub].freeze
  DIRECTIONS = %w[inbound outbound].freeze
  STATUSES   = %w[pending sent delivered failed].freeze

  validates :channel,   inclusion: { in: CHANNELS }
  validates :direction, inclusion: { in: DIRECTIONS }
  validates :recipient, :body, presence: true
  validates :status,    inclusion: { in: STATUSES }

  before_validation -> { self.status ||= "pending" }

  scope :recent,   -> { order(created_at: :desc) }
  scope :inbound,  -> { where(direction: "inbound") }
  scope :outbound, -> { where(direction: "outbound") }
  scope :pending,  -> { where(status: "pending") }
  scope :via,      ->(channel) { where(channel:) }

  def deliver!
    Channel.adapter_for(channel).new(self).deliver!
  end

  private

  def envelope_payload
    {
      agent_did:  agent.did,
      channel:    channel,
      direction:  direction,
      recipient:  recipient,
      body_hash:  Digest::SHA256.hexdigest(body.to_s),
      created_at: created_at&.iso8601
    }
  end
end
