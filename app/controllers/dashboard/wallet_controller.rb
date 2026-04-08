require "net/http"

class Dashboard::WalletController < Dashboard::ApplicationController
  BASE_RPC      = "https://mainnet.base.org"
  USDC_CONTRACT = "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913"
  USDC_DECIMALS = 6

  def show
    @usdc_balance  = fetch_usdc_balance(current_agent.wallet_address)
    @onramp_url    = coinbase_onramp_url(current_agent.wallet_address)
    @daily_spent   = current_agent.daily_spending_usdc.round(4)
    @daily_limit   = current_agent.spending_limit_usdc_daily&.to_f
    @recent_payments = current_agent.payment_authorizations.recent.limit(10)
  end

  private

  def fetch_usdc_balance(address)
    # ERC-20 balanceOf(address) call
    # Function selector: 0x70a08231
    # Padded address: 32 bytes, left-padded with zeros
    padded = address.downcase.delete_prefix("0x").rjust(64, "0")
    data   = "0x70a08231#{padded}"

    uri  = URI(BASE_RPC)
    body = {
      jsonrpc: "2.0",
      method:  "eth_call",
      params:  [{ to: USDC_CONTRACT, data: }, "latest"],
      id:      1
    }.to_json

    res = Net::HTTP.post(uri, body, "Content-Type" => "application/json")
    hex = JSON.parse(res.body).dig("result")
    return nil unless hex && hex != "0x"

    (hex.to_i(16).to_f / 10 ** USDC_DECIMALS).round(2)
  rescue
    nil
  end

  def coinbase_onramp_url(address)
    api_key = Rails.application.credentials.coinbase_api_key
    return nil unless api_key.present?

    session_token = fetch_coinbase_session_token(address, api_key)
    return nil unless session_token

    "https://pay.coinbase.com/buy?sessionToken=#{session_token}"
  rescue
    nil
  end

  def fetch_coinbase_session_token(address, api_key)
    uri  = URI("https://api.coinbase.com/onramp/v1/token")
    req  = Net::HTTP::Post.new(uri)
    req["Content-Type"]  = "application/json"
    req["Authorization"] = "Bearer #{api_key}"
    req.body = {
      destination_wallets: [{
        address:,
        assets:             ["USDC"],
        supported_networks: ["base"]
      }]
    }.to_json

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    res  = http.request(req)
    JSON.parse(res.body)["token"]
  rescue
    nil
  end
end
