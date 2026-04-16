require "net/http"

# UsdcTransferService — agent-initiated USDC transfer on Base mainnet.
#
# The agent signs a transferWithAuthorization (EIP-3009, gasless).
# The platform wallet submits the transaction and pays gas.
#
# Usage:
#   result = UsdcTransferService.call(agent:, to: "0x...", amount_usdc: 0.50)
#   # => { tx_hash: "0x...", amount_usdc: 0.5, to: "0x...", from: "0x..." }
#
class UsdcTransferService
  BASE_RPC      = "https://mainnet.base.org"
  USDC_CONTRACT = "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913"
  USDC_DECIMALS = 6
  CHAIN_ID      = 8453
  GAS_LIMIT     = 100_000

  # transferWithAuthorization(address,address,uint256,uint256,uint256,bytes32,uint8,bytes32,bytes32)
  TRANSFER_WITH_AUTH_SELECTOR = "58164f28"

  Error = Class.new(StandardError)

  def self.call(agent:, to:, amount_usdc:, memo: nil)
    new(agent:, to:, amount_usdc:, memo:).call
  end

  def initialize(agent:, to:, amount_usdc:, memo: nil)
    @agent       = agent
    @to          = to.to_s.strip
    @amount_usdc = amount_usdc.to_f
    @memo        = memo
  end

  def call
    validate!

    # 1. Build and sign the EIP-3009 authorization (agent's key)
    auth      = build_authorization
    signature = sign_authorization(auth)
    v, r, s   = split_signature(signature)

    # 2. Encode calldata
    calldata = encode_transfer_with_authorization(
      from:         @agent.wallet_address,
      to:           @to,
      value:        auth[:value],
      valid_after:  auth[:valid_after],
      valid_before: auth[:valid_before],
      nonce:        auth[:nonce],
      v:, r:, s:
    )

    # 3. Submit via platform wallet
    tx_hash = submit_transaction(calldata)

    # 4. Record the transfer
    record_transfer(tx_hash, auth)

    {
      tx_hash:     tx_hash,
      amount_usdc: @amount_usdc,
      to:          @to,
      from:        @agent.wallet_address,
      explorer:    "https://basescan.org/tx/#{tx_hash}"
    }
  end

  private

  def validate!
    raise Error, "to address is required"           if @to.blank?
    raise Error, "amount_usdc must be positive"     unless @amount_usdc > 0
    raise Error, "invalid to address"               unless @to.match?(/\A0x[0-9a-fA-F]{40}\z/)
    raise Error, "cannot transfer to yourself"      if @to.downcase == @agent.wallet_address.downcase

    available = @agent.available_usdc.to_f
    raise Error, "insufficient balance: #{available} USDC available" if @amount_usdc > available

    daily_limit = @agent.spending_limit_usdc_daily.to_f
    if daily_limit > 0
      spent_today = @agent.payment_authorizations
        .where("created_at >= ?", Time.current.beginning_of_day)
        .where(status: "settled")
        .sum(:amount)
        .to_f
      if spent_today + @amount_usdc > daily_limit
        raise Error, "daily spending limit exceeded (#{daily_limit} USDC/day)"
      end
    end

    raise Error, "PLATFORM_PRIVATE_KEY not configured" if platform_key.nil?
  end

  def build_authorization
    {
      from:         @agent.wallet_address,
      to:           @to,
      value:        (@amount_usdc * 10**USDC_DECIMALS).to_i,
      valid_after:  0,
      valid_before: Time.current.to_i + 300,
      nonce:        "0x" + SecureRandom.hex(32)
    }
  end

  def sign_authorization(auth)
    typed_data = {
      types: {
        EIP712Domain: [
          { name: "name",              type: "string" },
          { name: "version",           type: "string" },
          { name: "chainId",           type: "uint256" },
          { name: "verifyingContract", type: "address" }
        ],
        TransferWithAuthorization: [
          { name: "from",        type: "address" },
          { name: "to",         type: "address" },
          { name: "value",       type: "uint256" },
          { name: "validAfter",  type: "uint256" },
          { name: "validBefore", type: "uint256" },
          { name: "nonce",       type: "bytes32" }
        ]
      },
      primaryType: "TransferWithAuthorization",
      domain: {
        name:              "USD Coin",
        version:           "2",
        chainId:           CHAIN_ID,
        verifyingContract: USDC_CONTRACT
      },
      message: {
        from:        auth[:from],
        to:          auth[:to],
        value:       auth[:value],
        validAfter:  auth[:valid_after],
        validBefore: auth[:valid_before],
        nonce:       auth[:nonce]
      }
    }

    agent_key = Eth::Key.new(priv: @agent.send(:encrypted_private_key))
    agent_key.sign_typed_data(typed_data)
  end

  def split_signature(hex_sig)
    sig = hex_sig.delete_prefix("0x")
    r   = "0x" + sig[0, 64]
    s   = "0x" + sig[64, 64]
    v   = sig[128, 2].to_i(16)
    v   = v < 27 ? v + 27 : v
    [ v, r, s ]
  end

  def encode_transfer_with_authorization(from:, to:, value:, valid_after:, valid_before:, nonce:, v:, r:, s:)
    selector = [ TRANSFER_WITH_AUTH_SELECTOR ].pack("H*")

    encoded = Eth::Abi.encode(
      [ "address", "address", "uint256", "uint256", "uint256", "bytes32", "uint8", "bytes32", "bytes32" ],
      [
        from,
        to,
        value,
        valid_after,
        valid_before,
        [ nonce.delete_prefix("0x") ].pack("H*"),
        v,
        [ r.delete_prefix("0x") ].pack("H*"),
        [ s.delete_prefix("0x") ].pack("H*")
      ]
    )

    "0x" + selector.unpack1("H*") + encoded.unpack1("H*")
  end

  def submit_transaction(calldata)
    key          = platform_key
    client_nonce = fetch_nonce(key.address.to_s)
    gas_price    = fetch_gas_price

    tx = Eth::Tx::Legacy.new(
      nonce:     client_nonce,
      gas_price: gas_price,
      gas_limit: GAS_LIMIT,
      to:        USDC_CONTRACT,
      value:     0,
      data:      calldata,
      chain_id:  CHAIN_ID
    )
    tx.sign(key)

    result = rpc_call("eth_sendRawTransaction", [ "0x#{tx.hex}" ])
    raise Error, "broadcast failed: #{result["error"]&.dig("message")}" if result["error"]

    result["result"]
  end

  def record_transfer(tx_hash, auth)
    @agent.payment_authorizations.create!(
      resource_url:  "usdc:transfer:#{@to}",
      pay_to:        @to,
      amount:        auth[:value],
      asset:         USDC_CONTRACT,
      network:       "base",
      nonce:         auth[:nonce],
      valid_after:   auth[:valid_after],
      valid_before:  auth[:valid_before],
      signature:     tx_hash,
      status:        "settled",
      metadata:      { memo: @memo, tx_hash:, type: "transfer" }.compact
    )

    Rails.event.notify("agent.usdc.transferred",
      agent_id:    @agent.id,
      to:          @to,
      amount_usdc: @amount_usdc,
      tx_hash:
    )
  end

  def fetch_nonce(address)
    result = rpc_call("eth_getTransactionCount", [ address, "pending" ])
    result["result"].to_i(16)
  end

  def fetch_gas_price
    result = rpc_call("eth_gasPrice", [])
    (result["result"].to_i(16) * 1.2).to_i  # 20% buffer
  end

  def rpc_call(method, params)
    uri  = URI(BASE_RPC)
    body = { jsonrpc: "2.0", method:, params:, id: 1 }.to_json
    res  = Net::HTTP.post(uri, body, "Content-Type" => "application/json")
    JSON.parse(res.body)
  end

  def platform_key
    pk = ENV["PLATFORM_PRIVATE_KEY"].presence
    return nil unless pk
    @platform_key ||= Eth::Key.new(priv: pk)
  end
end
