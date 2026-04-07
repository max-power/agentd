ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Fixtures
    fixtures :all

    # Helper: create a provisioned agent with a unique handle
    def build_agent(handle: "test-#{SecureRandom.hex(4)}", **attrs)
      Agent.create!(handle:, name: handle.humanize, **attrs)
    end

    # Helper: fake 768-dim embedding (avoids Ollama dependency in tests)
    FAKE_EMBEDDING = Array.new(768) { rand(-1.0..1.0) }.freeze

    # Helper: stub EmbeddingService.embed for the duration of a block
    def with_fake_embeddings
      original = EmbeddingService.method(:embed)
      EmbeddingService.define_singleton_method(:embed) { |_text| FAKE_EMBEDDING.dup }
      yield
    ensure
      EmbeddingService.define_singleton_method(:embed, original)
    end
  end
end

module ActionDispatch
  class IntegrationTest
    # POST a JSON-RPC call to /mcp and return parsed result/error
    def mcp_call(tool, arguments = {}, agent:)
      post "/mcp",
        params:  { jsonrpc: "2.0", id: 1, method: "tools/call",
                   params: { name: tool, arguments: } }.to_json,
        headers: { "Content-Type" => "application/json",
                   "Authorization" => "Bearer #{agent.api_key}" }
      body = JSON.parse(response.body)
      body.dig("result", "content", 0, "text")&.then { JSON.parse(_1) } ||
        body["error"]
    end

    def mcp_batch(calls, agent:)
      payload = calls.map.with_index(1) do |(tool, args), i|
        { jsonrpc: "2.0", id: i, method: "tools/call",
          params: { name: tool, arguments: args || {} } }
      end
      post "/mcp",
        params:  payload.to_json,
        headers: { "Content-Type" => "application/json",
                   "Authorization" => "Bearer #{agent.api_key}" }
      JSON.parse(response.body)
    end

    def admin_get(path)
      get path, headers: { "Authorization" => "Basic #{Base64.strict_encode64('admin:relay')}" }
    end
  end
end
