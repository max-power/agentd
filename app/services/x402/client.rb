module X402
  # Wraps an HTTP request with automatic x402 payment handling.
  #
  # Flow:
  #   1. Make the request
  #   2. If 402 → parse requirements → sign EIP-3009 authorization → retry with X-Payment header
  #   3. Record the payment authorization
  #   4. Return { status:, headers:, body:, payment: }
  class Client
    MAX_AMOUNT_DEFAULT = "1.00"

    attr_reader :agent

    def initialize(agent:)
      @agent = agent
    end

    def fetch(url, method: "GET", headers: {}, body: nil, max_amount_usdc: nil)
      max_usdc = (max_amount_usdc || MAX_AMOUNT_DEFAULT).to_f

      response = make_request(url, method:, headers:, body:)

      if response.status == 402
        requirements = parse_requirements(response)
        validate_requirements!(requirements, max_usdc:)

        authorization = sign_and_record(requirements)
        payment_header = authorization.x_payment_header

        response = make_request(
          url, method:, body:,
          headers: headers.merge("X-Payment" => payment_header)
        )

        new_status = response.success? ? "settled" : "failed"
        authorization.update!(response_status: response.status, status: new_status)

        event_name = "agent.payment.#{new_status}"
        Rails.event.notify(event_name,
          agent_id:     agent.id,
          payment_id:   authorization.id,
          amount_usdc:  authorization.amount.to_f / 1_000_000,
          resource_url: authorization.resource_url,
          network:      authorization.network)

        { status: response.status, headers: response.headers.to_h,
          body: parse_body(response), payment: authorization_summary(authorization) }
      else
        { status: response.status, headers: response.headers.to_h,
          body: parse_body(response), payment: nil }
      end
    end

    private

    def make_request(url, method:, headers:, body:)
      conn = Faraday.new do |f|
        f.options.timeout      = 30
        f.options.open_timeout = 10
      end

      conn.run_request(method.downcase.to_sym, url, body, headers)
    end

    def parse_requirements(response)
      raw = response.headers["x-payment-requirements"] ||
            response.headers["X-Payment-Requirements"]
      raise X402::Error, "402 response missing X-Payment-Requirements header" unless raw

      JSON.parse(raw)
    rescue JSON::ParserError
      raise X402::Error, "Could not parse X-Payment-Requirements: #{raw}"
    end

    def validate_requirements!(requirements, max_usdc:)
      network = requirements["network"] || "base"
      unless %w[base base-sepolia].include?(network)
        raise X402::Error, "Unsupported network: #{network}"
      end

      # maxAmountRequired is in USDC smallest unit (6 decimals)
      amount_usdc = requirements["maxAmountRequired"].to_f / 1_000_000.0
      if amount_usdc > max_usdc
        raise X402::Error,
          "Payment of #{amount_usdc} USDC exceeds agent limit of #{max_usdc} USDC"
      end
    end

    def sign_and_record(requirements)
      authorization = Eip3009Signer.new(agent:, requirements:).sign
      authorization.save!
      authorization
    end

    def parse_body(response)
      JSON.parse(response.body)
    rescue JSON::ParserError
      response.body
    end

    def authorization_summary(auth)
      {
        id:       auth.id,
        amount:   "#{auth.amount.to_f / 1_000_000} USDC",
        pay_to:   auth.pay_to,
        network:  auth.network,
        status:   auth.status,
        resource: auth.resource_url
      }
    end
  end

  class Error < StandardError; end
end
