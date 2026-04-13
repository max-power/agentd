module X402
  # Verifies an incoming X-Payment header for a paid publication.
  #
  # Flow:
  #   1. Parse the X-Payment JSON header
  #   2. Reconstruct the EIP-712 typed data
  #   3. Recover signer address and confirm it matches `from`
  #   4. Validate to == recipient, value >= required, not expired, nonce unused
  #   5. Record an inbound PaymentAuthorization and return it
  class PaymentVerifier
    USDC_CONTRACTS = X402::Eip3009Signer::USDC_CONTRACTS
    CHAIN_IDS      = X402::Eip3009Signer::CHAIN_IDS

    attr_reader :agent, :header, :required_usdc, :resource_url

    def initialize(agent:, header:, required_usdc:, resource_url:)
      @agent        = agent
      @header       = header
      @required_usdc = required_usdc.to_f
      @resource_url  = resource_url
    end

    # Returns a saved PaymentAuthorization on success, raises X402::Error on failure.
    def verify!
      payload      = parse_header!
      auth         = payload.dig("payload", "authorization") or raise Error, "Missing authorization"
      signature    = payload.dig("payload", "signature")     or raise Error, "Missing signature"
      network      = payload["network"] || "base"

      from         = auth["from"].to_s.downcase
      to           = auth["to"].to_s.downcase
      value        = auth["value"].to_i
      valid_before = auth["validBefore"].to_i
      nonce        = auth["nonce"].to_s
      asset        = USDC_CONTRACTS.fetch(network) { raise Error, "Unsupported network: #{network}" }

      # 1. Recipient must be this agent's wallet
      unless to == agent.wallet_address.downcase
        raise Error, "Payment recipient #{to} does not match agent wallet #{agent.wallet_address}"
      end

      # 2. Amount must cover the price (value is in USDC smallest unit, 6 decimals)
      amount_usdc = value / 1_000_000.0
      if amount_usdc < required_usdc
        raise Error, "Payment of #{amount_usdc} USDC is less than required #{required_usdc} USDC"
      end

      # 3. Authorization must not be expired
      if valid_before < Time.current.to_i
        raise Error, "Payment authorization expired at #{Time.at(valid_before).iso8601}"
      end

      # 4. Nonce must not have been used before (inbound only — outbound records use same table)
      if PaymentAuthorization.where("metadata->>'direction' = ?", "inbound").exists?(nonce: nonce)
        raise Error, "Payment nonce already used — possible replay attack"
      end

      # 5. Verify EIP-712 signature — recover signer and confirm it matches `from`
      typed_data = build_typed_data(
        network:,
        asset:,
        from:        auth["from"],
        to:          auth["to"],
        value:,
        valid_after:  auth["validAfter"].to_i,
        valid_before:,
        nonce:
      )

      recovered = recover_signer(typed_data, signature)
      unless recovered.downcase == from
        raise Error, "Signature invalid: recovered #{recovered}, expected #{from}"
      end

      # 6. Record and return
      PaymentAuthorization.create!(
        agent:,
        resource_url:,
        pay_to:       agent.wallet_address,
        amount:       value.to_s,
        asset:,
        network:,
        nonce:,
        valid_after:  auth["validAfter"].to_i,
        valid_before:,
        signature:,
        status:          "settled",
        response_status: 200,
        metadata: { from:, direction: "inbound" }
      )
    end

    private

    def parse_header!
      JSON.parse(header)
    rescue JSON::ParserError
      raise Error, "Invalid X-Payment header: not valid JSON"
    end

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
          value:       value,
          validAfter:  valid_after,
          validBefore: valid_before,
          nonce:       nonce
        }
      }
    end

    def recover_signer(typed_data, signature)
      public_key = Eth::Signature.recover_typed_data(typed_data, signature)
      Eth::Util.public_key_to_address(public_key).to_s.downcase
    rescue => e
      raise Error, "Could not recover signer: #{e.message}"
    end
  end
end
