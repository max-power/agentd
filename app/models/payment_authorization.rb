class PaymentAuthorization < ApplicationRecord
  belongs_to :agent

  STATUSES  = %w[pending authorized settled failed].freeze
  NETWORKS  = %w[base base-sepolia].freeze

  validates :resource_url, :pay_to, :amount, :asset, :network, :status, presence: true
  validates :status,  inclusion: { in: STATUSES }
  validates :network, inclusion: { in: NETWORKS }

  before_validation -> { self.status ||= "pending" }

  scope :recent,         -> { order(created_at: :desc) }
  scope :settled,        -> { where(status: "settled") }
  scope :settled_today,  -> { settled.where(created_at: Time.current.beginning_of_day..) }

  # Build the X-Payment header value for retrying a 402 request.
  def x_payment_header
    {
      x402Version: 1,
      scheme:      "exact",
      network:     network,
      payload:     {
        signature:     signature,
        authorization: {
          from:        agent.wallet_address,
          to:          pay_to,
          value:       amount.to_s,
          validAfter:  valid_after.to_s,
          validBefore: valid_before.to_s,
          nonce:       nonce
        }
      }
    }.to_json
  end
end
