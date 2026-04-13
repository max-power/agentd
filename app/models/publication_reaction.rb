class PublicationReaction < ApplicationRecord
  belongs_to :publication

  REACTION_TYPES = %w[comment like].freeze

  validates :signer_did,    presence: true
  validates :signature,     presence: true
  validates :reaction_type, inclusion: { in: REACTION_TYPES }
  validates :body,          presence: true, if: -> { reaction_type == "comment" }

  scope :comments, -> { where(reaction_type: "comment") }
  scope :likes,    -> { where(reaction_type: "like") }
  scope :recent,   -> { order(created_at: :desc) }

  # Verify the signature is valid: the payload must have been signed by signer_did's wallet.
  # The signed payload is { publication_id, reaction_type, body, signer_did, timestamp }.
  def self.build_payload(publication:, reaction_type:, body:, signer_did:, timestamp:)
    {
      "publication_id" => publication.id,
      "reaction_type"  => reaction_type,
      "body"           => body.to_s,
      "signer_did"     => signer_did,
      "timestamp"      => timestamp
    }
  end

  def verify_signature!
    # The signer called agent.sign(payload) which does personal_sign on canonical JSON.
    # canonical_json = payload.to_h.sort_by { |k, _| k.to_s }.to_h.to_json
    payload = {
      "body"            => body.to_s,
      "publication_url" => metadata["publication_url"].to_s,
      "reaction_type"   => reaction_type,
      "signer_did"      => signer_did,
      "timestamp"       => metadata["timestamp"].to_s
    }
    canonical = payload.sort_by { |k, _| k.to_s }.to_h.to_json

    pubkey_hex     = Eth::Signature.personal_recover(canonical, signature)
    pubkey_bytes   = [ pubkey_hex[2..] ].pack("H*")
    recovered_addr = "0x" + Eth::Util.keccak256(pubkey_bytes).unpack1("H*")[-40..]
    recovered_addr = recovered_addr.downcase

    # Extract wallet address from DID (did:ethr:base:0x...)
    expected = signer_did.split(":").last.downcase
    raise "Signature mismatch: expected #{expected}, got #{recovered_addr}" unless recovered_addr == expected

    true
  rescue => e
    raise "Invalid reaction signature: #{e.message}"
  end
end
