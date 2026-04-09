require "net/http"

class Dashboard::WalletController < Dashboard::ApplicationController
  def show
    @usdc_balance    = UsdcBalanceService.balance(current_agent.wallet_address)&.round(2)
    @escrowed_usdc   = current_agent.escrowed_usdc.to_f
    @earned_usdc     = current_agent.earned_usdc.to_f
    @onramp_url      = coinbase_onramp_url(current_agent.wallet_address)
    @daily_spent     = current_agent.daily_spending_usdc.round(4)
    @daily_limit     = current_agent.spending_limit_usdc_daily&.to_f
    @recent_payments = current_agent.payment_authorizations.recent.limit(10)
  end

  private

  def coinbase_onramp_url(address)
    key_id     = Rails.application.credentials.dig(:coinbase, :key_id)
    key_secret = Rails.application.credentials.dig(:coinbase, :key_secret)
    client_key = Rails.application.credentials.dig(:coinbase, :client_api_key)

    if key_id.present? && key_secret.present?
      token = fetch_coinbase_session_token(address, key_id, key_secret)
      return "https://pay.coinbase.com/buy?sessionToken=#{token}" if token
    end

    # Fallback: use client API key as appId
    if client_key.present?
      params = URI.encode_www_form(
        appId:              client_key,
        defaultNetwork:     "base",
        defaultAsset:       "USDC",
        destinationWallets: [{ address:, assets: ["USDC"], supportedNetworks: ["base"] }].to_json
      )
      return "https://pay.coinbase.com/buy/select-asset?#{params}"
    end

    nil
  rescue
    nil
  end

  def fetch_coinbase_session_token(address, key_id, key_secret)
    uri = URI("https://api.coinbase.com/onramp/v1/token")

    # Coinbase CDP uses ES256 JWT for authentication
    private_key = OpenSSL::PKey::EC.new(key_secret)
    payload = {
      iss: "cdp",
      nbf: Time.now.to_i,
      exp: Time.now.to_i + 120,
      sub: key_id,
      uri: "POST api.coinbase.com/onramp/v1/token"
    }
    jwt = JWT.encode(payload, private_key, "ES256", { kid: key_id, nonce: SecureRandom.hex(16) })

    req = Net::HTTP::Post.new(uri)
    req["Content-Type"]  = "application/json"
    req["Authorization"] = "Bearer #{jwt}"
    req.body = {
      destination_wallets: [{
        address:,
        assets:             ["USDC"],
        supported_networks: ["base"]
      }]
    }.to_json

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    JSON.parse(http.request(req).body)["token"]
  rescue => e
    Rails.logger.warn "[WalletController] Coinbase session token error: #{e.message}"
    nil
  end
end
