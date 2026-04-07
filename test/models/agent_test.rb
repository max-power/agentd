require "test_helper"

class AgentTest < ActiveSupport::TestCase
  test "provisions full identity on create" do
    agent = build_agent(handle: "id-test-#{SecureRandom.hex(3)}")

    assert_match /\A0x[0-9a-f]{40}\z/i, agent.wallet_address
    assert_match /\Adid:ethr:0x/,        agent.did
    assert_equal 130,                    agent.public_key.length   # 04<x><y>
    assert_equal 64,                     agent.api_key.length
    assert agent.encrypted_private_key.present?
    assert agent.rsa_public_key.present?
    assert agent.encrypted_rsa_private_key.present?
  end

  test "sets email from handle and domain" do
    agent = build_agent(handle: "email-test-#{SecureRandom.hex(3)}")
    assert_match /@/, agent.email
    assert agent.email.start_with?("email-test-")
  end

  test "nostr_pubkey is x-coordinate of public key" do
    agent = build_agent(handle: "nostr-test-#{SecureRandom.hex(3)}")
    assert_equal agent.public_key[2, 64], agent.nostr_pubkey
    assert_equal 64, agent.nostr_pubkey.length
  end

  test "nostr_npub starts with npub" do
    agent = build_agent(handle: "npub-test-#{SecureRandom.hex(3)}")
    assert agent.nostr_npub.start_with?("npub")
  end

  test "sign and verify round-trip" do
    agent   = build_agent(handle: "sign-test-#{SecureRandom.hex(3)}")
    payload = { message: "hello", ts: Time.now.to_i }
    sig     = agent.sign(payload)

    assert agent.verify(payload, sig)
    assert_not agent.verify({ message: "tampered" }, sig)
  end

  test "validates handle format" do
    agent = Agent.new(handle: "BAD HANDLE!")
    assert_not agent.valid?
    assert agent.errors[:handle].any? { |e| e.include?("lowercase") || e.include?("invalid") }
  end

  test "daily_spending_usdc sums only settled payments from today" do
    agent = build_agent(handle: "spend-test-#{SecureRandom.hex(3)}")

    agent.payment_authorizations.create!(
      resource_url: "https://example.com", pay_to: "0xabc", amount: "2000000",
      asset: "USDC", network: "base", nonce: SecureRandom.hex, status: "settled",
      valid_after: 0, valid_before: 2_000_000_000, signature: "0xsig"
    )
    agent.payment_authorizations.create!(
      resource_url: "https://example.com", pay_to: "0xabc", amount: "1000000",
      asset: "USDC", network: "base", nonce: SecureRandom.hex, status: "pending",
      valid_after: 0, valid_before: 2_000_000_000, signature: "0xsig"
    )

    assert_in_delta 2.0, agent.daily_spending_usdc, 0.001
  end

  test "spending_limit_exceeded? returns false when no limit set" do
    agent = build_agent(handle: "nolimit-#{SecureRandom.hex(3)}")
    assert_not agent.spending_limit_exceeded?(999.0)
  end

  test "spending_limit_exceeded? blocks when over limit" do
    agent = build_agent(handle: "limit-#{SecureRandom.hex(3)}",
                        spending_limit_usdc_daily: 5.0)
    assert agent.spending_limit_exceeded?(6.0)
    assert_not agent.spending_limit_exceeded?(4.99)
  end
end
