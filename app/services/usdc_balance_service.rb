class UsdcBalanceService
  BASE_RPC      = "https://mainnet.base.org"
  USDC_CONTRACT = "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913"
  USDC_DECIMALS = 6

  def self.balance(address)
    new(address).balance
  end

  def initialize(address)
    @address = address
  end

  def balance
    padded = @address.downcase.delete_prefix("0x").rjust(64, "0")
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
    return 0.0 unless hex && hex != "0x"

    hex.to_i(16).to_f / 10**USDC_DECIMALS
  rescue => e
    Rails.logger.warn "[UsdcBalanceService] balance fetch failed: #{e.message}"
    nil
  end
end
