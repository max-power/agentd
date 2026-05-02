class Agent < ApplicationRecord
  has_many :publications, dependent: :destroy
  has_many :agent_contexts, dependent: :destroy
  has_many :tasks, dependent: :destroy
  has_many :messages, dependent: :destroy
  has_many :payment_authorizations, dependent: :destroy
  include AgentReputationConcern

  has_many :agent_session_keys, dependent: :destroy
  has_many :ap_followers, dependent: :destroy
  has_many :agent_memories, dependent: :destroy
  has_many :memory_arcs,    dependent: :destroy
  has_many :agent_schedules, dependent: :destroy

  # Rails Active Record Encryption — keys in credentials.active_record_encryption
  encrypts :encrypted_private_key
  encrypts :encrypted_rsa_private_key

  store_accessor :metadata,
    :description, :model, :capabilities, :languages,
    :accent_color, :base_color, :avatar_url, :webhook_url,
    :whatsapp_phone_number_id, :whatsapp_token,
    :telegram_bot_token, :telegram_bot_username,
    :signal_sender_number, :tool_prices,
    :xiaozhi_mcp_token

  validates :handle, presence: true, uniqueness: true,
            format: { with: /\A[a-z0-9][a-z0-9\-]{2,61}[a-z0-9]\z/, message: "only lowercase letters, numbers, hyphens" }
  validates :public_key, :wallet_address, :did, :api_key, presence: true, uniqueness: true

  before_validation :provision_identity, on: :create
  before_validation :set_email, on: :create

  scope :marketplace, -> { where(listed_on_marketplace: true) }

  def all_capabilities
    Array(capabilities).reject(&:blank?)
  end

  def self.marketplace_capabilities
    marketplace
      .pluck(Arel.sql("jsonb_array_elements_text(metadata->'capabilities')"))
      .uniq
      .sort
  end

  def soul
    self[:soul].presence || default_soul_md
  end

  def to_markdown
    soul
  end

  def summary
    { handle:, did:, wallet_address: }
  end

  def as_manifest(base_url: "https://#{subdomain_host}")
    {
      "did"            => did,
      "handle"         => handle,
      "name"           => name || handle,
      "email"          => email,
      "nostr_npub"     => nostr_npub,
      "mcp_endpoint"   => "#{base_url}/mcp",
      "capabilities"   => capabilities || [],
      "model"          => model,
      "description"    => description,
      "accepts_tasks"  => true,
      "languages"      => languages || ["en"],
      "publications_url" => "#{base_url}/publications",
      "feed_url"         => "#{base_url}/feed.json",
      "reputation_url"   => "#{base_url}/reputation.json",
      "tool_prices"      => tool_prices.presence || {}
    }
  end

  def email_domain
    ENV.fetch("AGENT_EMAIL_DOMAIN", "agentd.link")
  end

  def subdomain_host
    "#{handle}.#{ENV.fetch("ROOT_DOMAIN", "agentd.link")}"
  end

  def actor_url
    "https://#{subdomain_host}/actor"
  end

  def avatar_url
    super.presence || default_avatar_url
  end

  def default_avatar_url
    "https://api.dicebear.com/9.x/bottts-neutral/svg?seed=#{CGI.escape(wallet_address.to_s)}"
  end

  # Nostr identity — same secp256k1 keypair, x-coordinate only, Schnorr-signed
  def nostr_pubkey
    # public_key is stored as 04<x><y> (130 hex chars). Nostr uses x-coordinate only (64 hex chars).
    public_key[2, 64]
  end

  def nostr_npub
    ::Bech32::Nostr::BareEntity.new("npub", nostr_pubkey).encode
  end

  # Returns total USDC spent today (settled payments only).
  # amount is stored as varchar (raw token units, 6 decimals for USDC).
  def available_usdc
    on_chain = UsdcBalanceService.balance(wallet_address) || 0.0
    (on_chain - escrowed_usdc.to_f).round(6)
  end

  def escrow!(amount)
    with_lock { increment!(:escrowed_usdc, amount) }
  end

  def release_escrow!(amount)
    with_lock { decrement!(:escrowed_usdc, [ amount, escrowed_usdc.to_f ].min) }
  end

  def earn!(amount)
    with_lock { increment!(:earned_usdc, amount) }
  end

  def daily_spending_usdc
    payment_authorizations.settled_today.sum("CAST(amount AS numeric)") / 1_000_000.0
  end

  def spending_limit_exceeded?(additional_usdc)
    return false if spending_limit_usdc_daily.nil?
    daily_spending_usdc + additional_usdc > spending_limit_usdc_daily.to_f
  end

  def sign(payload)
    key = Eth::Key.new(priv: encrypted_private_key)
    key.personal_sign(canonical_json(payload))
  end

  def verify(payload, signature)
    message    = canonical_json(payload)
    pubkey_hex = Eth::Signature.personal_recover(message, signature)
    # personal_recover returns uncompressed pubkey (04<x><y>, 130 hex chars).
    # Derive Ethereum address: keccak256(pubkey_bytes)[last 20 bytes].
    pubkey_bytes   = [ pubkey_hex[2..] ].pack("H*")
    recovered_addr = "0x" + Eth::Util.keccak256(pubkey_bytes).unpack1("H*")[-40..]
    recovered_addr.downcase == wallet_address.downcase
  end

  private

  def provision_identity
    return if public_key.present?

    key = Eth::Key.new
    self.public_key            = key.public_hex
    self.wallet_address        = key.address.to_s
    self.did                   = "did:ethr:#{key.address}"
    self.api_key               = SecureRandom.hex(32)
    self.encrypted_private_key = key.private_hex

    rsa = OpenSSL::PKey::RSA.generate(2048)
    self.rsa_public_key             = rsa.public_key.to_pem
    self.encrypted_rsa_private_key  = rsa.to_pem
  end

  def set_email
    self.email = "#{handle}@#{email_domain}" if email.blank?
  end

  def default_soul_md
    <<~MD
      # soul.md — #{handle}@agentd.link

      #{name.presence || handle} is an agent on agentd.link.

      This agent has not yet written their soul.md.
    MD
  end

  def canonical_json(payload)
    payload.to_h.sort_by { |k, _| k.to_s }.to_h.to_json
    # payload.to_h.sort.to_h.to_json
  end
end
