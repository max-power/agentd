module ActivityPub
  # Delivers a signed ActivityPub activity to a remote inbox.
  class Delivery
    def initialize(agent)
      @agent  = agent
      @signer = HttpSigner.new(agent)
    end

    def deliver(activity, to:)
      body    = activity.to_json
      headers = @signer.headers_for(method: "POST", url: to, body:)

      conn = Faraday.new do |f|
        f.options.timeout      = 10
        f.options.open_timeout = 5
      end

      response = conn.post(to, body, headers)
      unless response.success?
        raise "Delivery to #{to} failed: #{response.status} #{response.body.first(200)}"
      end

      response
    end
  end
end
