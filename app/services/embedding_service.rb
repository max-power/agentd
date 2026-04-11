class EmbeddingService
  include LlmConfig

  DIMENSIONS = 768

  def self.embed(text)
    new.embed(text)
  end

  def embed(text)
    adapter.embed(text)
  end

  private

  def adapter
    @adapter ||= if openai_key.present?
      OpenAIAdapter.new(openai_key)
    else
      OllamaAdapter.new(ollama_url)
    end
  end

  # ─────────────────────────────────────────────────────────────────────────────

  class OllamaAdapter
    MODEL = "nomic-embed-text".freeze

    def initialize(url)
      @url = url
    end

    def embed(text)
      response = Faraday.post(
        "#{@url}/api/embed",
        { model: MODEL, input: text }.to_json,
        "Content-Type" => "application/json"
      )

      raise "Ollama embedding error: #{response.status}" unless response.success?

      JSON.parse(response.body).dig("embeddings", 0)
    rescue Faraday::ConnectionFailed => e
      raise "No embedding backend available. Set OPENAI_API_KEY or run Ollama locally. (#{e.message})"
    end
  end

  # ─────────────────────────────────────────────────────────────────────────────

  class OpenAIAdapter
    URL   = "https://api.openai.com/v1/embeddings".freeze
    MODEL = "text-embedding-3-small".freeze

    def initialize(api_key)
      @api_key = api_key
    end

    def embed(text)
      response = Faraday.post(
        URL,
        { model: MODEL, input: text, dimensions: EmbeddingService::DIMENSIONS }.to_json,
        "Content-Type"  => "application/json",
        "Authorization" => "Bearer #{@api_key}"
      )

      raise "OpenAI embedding error: #{response.status} #{response.body}" unless response.success?

      JSON.parse(response.body).dig("data", 0, "embedding")
    end
  end
end
