class EmbeddingService
  DIMENSIONS   = 768
  OLLAMA_URL   = (ENV["OLLAMA_URL"] || "http://localhost:11434").freeze
  OLLAMA_MODEL = "nomic-embed-text".freeze
  OPENAI_URL   = "https://api.openai.com/v1/embeddings".freeze
  OPENAI_MODEL = "text-embedding-3-small".freeze

  def self.embed(text)
    new.embed(text)
  end

  def embed(text)
    if openai_key.present?
      embed_openai(text)
    else
      embed_ollama(text)
    end
  end

  private

  def openai_key
    @openai_key ||= Rails.application.credentials.dig(:openai_api_key) ||
                    ENV["OPENAI_API_KEY"]
  end

  def embed_openai(text)
    response = Faraday.post(
      OPENAI_URL,
      { model: OPENAI_MODEL, input: text, dimensions: DIMENSIONS }.to_json,
      "Content-Type"  => "application/json",
      "Authorization" => "Bearer #{openai_key}"
    )

    raise "OpenAI embedding error: #{response.status} #{response.body}" unless response.success?

    JSON.parse(response.body).dig("data", 0, "embedding")
  end

  def embed_ollama(text)
    response = Faraday.post(
      "#{OLLAMA_URL}/api/embeddings",
      { model: OLLAMA_MODEL, prompt: text }.to_json,
      "Content-Type" => "application/json"
    )

    raise "Ollama embedding error: #{response.status}" unless response.success?

    JSON.parse(response.body)["embedding"]
  rescue Faraday::ConnectionFailed => e
    raise "No embedding backend available. Set OPENAI_API_KEY or run Ollama locally. (#{e.message})"
  end
end
