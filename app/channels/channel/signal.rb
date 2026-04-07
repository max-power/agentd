class Channel::Signal < Channel::Base
  # Signal does not have an official bot/API.
  # Stub for future integration via signal-cli, Callmebot, or a self-hosted bridge.
  #
  # Candidate integrations:
  #   - signal-cli REST API (https://github.com/bbernhard/signal-cli-rest-api)
  #   - AuxIn bridge when available

  def deliver!
    raise NotImplementedError, "Signal delivery not yet implemented. " \
      "Set up a signal-cli REST bridge and implement this adapter."
  end

  def self.parse_inbound(params, agent:)
    [{
      channel:     "signal",
      direction:   "inbound",
      recipient:   agent.handle,
      body:        params["message"] || params["text"] || params.to_json,
      external_id: params["timestamp"]&.to_s,
      metadata:    params
    }]
  end
end
