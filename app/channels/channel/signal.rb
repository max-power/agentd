class Channel::Signal < Channel::Base
  # Delivers via a self-hosted signal-cli REST API.
  # https://github.com/bbernhard/signal-cli-rest-api
  #
  # Required env:
  #   SIGNAL_CLI_URL          — base URL, e.g. http://localhost:8080
  #
  # Per-agent config (metadata):
  #   signal_sender_number    — the registered Signal number this agent sends from (+E.164)
  #
  # Outbound message.recipient must be an E.164 phone number (e.g. +31612345678).

  def deliver!
    response = client.post("/v2/send") do |req|
      req.body = {
        message:    message.body,
        number:     sender_number,
        recipients: [ message.recipient ]
      }.to_json
    end

    result = JSON.parse(response.body)
    error  = Array(result).first&.dig("error")
    raise "Signal error: #{error}" if error.present?

    timestamp = Array(result).first&.dig("timestamp")&.to_s
    mark_sent!(external_id: timestamp)
  rescue => e
    mark_failed!(e)
    raise
  end

  # Parse inbound webhook envelope from signal-cli REST API.
  # Configure signal-cli-rest-api to POST to /channels/signal/inbound?agent=<handle>
  def self.parse_inbound(params, agent:)
    envelope     = params["envelope"] || params
    data_message = envelope["dataMessage"]

    # Ignore read receipts, typing indicators, etc.
    return [] unless data_message&.dig("message").present?

    [{
      channel:     "signal",
      direction:   "inbound",
      recipient:   agent.handle,
      body:        data_message["message"].to_s,
      external_id: data_message["timestamp"]&.to_s,
      metadata: {
        from:        envelope["source"] || envelope["sourceNumber"],
        source_name: envelope["sourceName"],
        timestamp:   data_message["timestamp"]
      }
    }]
  end

  private

  def sender_number
    message.agent.signal_sender_number.presence ||
      ENV.fetch("SIGNAL_SENDER_NUMBER") { raise "No Signal sender number configured for @#{message.agent.handle}" }
  end

  def client
    @client ||= Faraday.new(api_url) do |f|
      f.headers["Content-Type"] = "application/json"
      f.options.timeout      = 10
      f.options.open_timeout = 5
    end
  end

  def api_url
    ENV.fetch("SIGNAL_CLI_URL", "http://localhost:8080")
  end
end
