module X402
  # Signs a USDC transferWithAuthorization using EIP-3009 + EIP-712.
  # The service receiving payment submits the transaction — the agent just signs.
  class Eip3009Signer
    # USDC contract addresses
    USDC_CONTRACTS = {
      "base"         => "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913",
      "base-sepolia" => "0x036CbD53842c5426634e7929541eC2318f3dCF7e"
    }.freeze

    CHAIN_IDS = {
      "base"         => 8453,
      "base-sepolia" => 84532
    }.freeze

    attr_reader :agent, :requirements

    def initialize(agent:, requirements:)
      @agent        = agent
      @requirements = requirements
    end

    # Returns a PaymentAuthorization (unsaved) with signature attached.
    def sign
      now         = Time.current.to_i
      valid_after  = 0
      valid_before = now + 300  # 5 min window
      nonce        = "0x" + SecureRandom.hex(32)
      network      = requirements["network"] || "base"
      amount       = requirements["maxAmountRequired"].to_s
      pay_to       = requirements["payTo"]
      asset        = requirements["asset"] || USDC_CONTRACTS.fetch(network)

      typed_data = build_typed_data(
        network:,
        asset:,
        from:         agent.wallet_address,
        to:           pay_to,
        value:        amount,
        valid_after:,
        valid_before:,
        nonce:
      )

      key       = Eth::Key.new(priv: agent.send(:encrypted_private_key))
      signature = key.sign_typed_data(typed_data)

      PaymentAuthorization.new(
        agent:,
        resource_url:  requirements["resource"],
        pay_to:,
        amount:,
        asset:,
        network:,
        nonce:,
        valid_after:,
        valid_before:,
        signature:,
        status: "authorized"
      )
    end

    private

    def build_typed_data(network:, asset:, from:, to:, value:, valid_after:, valid_before:, nonce:)
      {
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
          chainId:           CHAIN_IDS.fetch(network),
          verifyingContract: asset
        },
        message: {
          from:        from,
          to:          to,
          value:       value.to_i,
          validAfter:  valid_after,
          validBefore: valid_before,
          nonce:       nonce
        }
      }
    end
  end
end
