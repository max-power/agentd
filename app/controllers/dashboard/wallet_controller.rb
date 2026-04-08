require "net/http"

class Dashboard::WalletController < Dashboard::ApplicationController
  def show
    @eth_balance = fetch_eth_balance(current_agent.wallet_address)
  end

  private

  def fetch_eth_balance(address)
    uri  = URI("https://cloudflare-eth.com")
    body = { jsonrpc: "2.0", method: "eth_getBalance", params: [address, "latest"], id: 1 }.to_json
    res  = Net::HTTP.post(uri, body, "Content-Type" => "application/json")
    hex  = JSON.parse(res.body).dig("result")
    hex ? (hex.to_i(16).to_f / 1e18).round(6) : nil
  rescue
    nil
  end
end
