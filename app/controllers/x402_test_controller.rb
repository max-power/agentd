
# Dev-only controller to simulate an x402-protected resource.
# Lets us test the full payment flow locally without a real USDC balance.
class X402TestController < ApplicationController
  PRICE_USDC = 100_000  # $0.10 in USDC (6 decimals)
  PAYTO      = "0x000000000000000000000000000000000000dEaD"  # burn address for testing

  def resource
    payment_header = request.headers["X-Payment"]

    if payment_header.blank?
      requirements = {
        scheme:             "exact",
        network:            "base-sepolia",
        maxAmountRequired:  PRICE_USDC,
        resource:           request.url,
        description:        "Access to premium agent resource",
        mimeType:           "application/json",
        payTo:              PAYTO,
        maxTimeoutSeconds:  300,
        asset:              X402::Eip3009Signer::USDC_CONTRACTS["base-sepolia"],
        extra:              { name: "USDC", version: "2" }
      }

      response.headers["X-Payment-Requirements"] = requirements.to_json
      render json: { error: "Payment required", requirements: }, status: :payment_required
    else
      parsed = JSON.parse(payment_header)
      # In production: verify the EIP-3009 signature on-chain.
      # Here we just check the structure is valid.
      auth = parsed.dig("payload", "authorization")
      raise "Invalid payment" unless auth&.key?("signature") || parsed.dig("payload", "signature")

      render json: {
        message:   "Paid access granted",
        resource:  "Here is your premium content.",
        paid_by:   parsed.dig("payload", "authorization", "from"),
        amount:    "#{PRICE_USDC.to_f / 1_000_000} USDC",
        timestamp: Time.current.iso8601
      }
    end
  rescue JSON::ParserError
    render json: { error: "Invalid X-Payment header" }, status: :bad_request
  end
end
