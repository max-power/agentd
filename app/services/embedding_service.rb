class EmbeddingService
  MODEL        = "nomic-embed-text".freeze
  OLLAMA_URL   = "http://localhost:11434".freeze
  DIMENSIONS   = 768

  def self.embed(text)
    new.embed(text)
  end

  def embed(text)
    response = Faraday.post(
      "#{OLLAMA_URL}/api/embeddings",
      { model: MODEL, prompt: text }.to_json,
      "Content-Type" => "application/json"
    )

    raise "Ollama embedding error: #{response.status}" unless response.success?

    data = JSON.parse(response.body)
    data["embedding"]
  rescue Faraday::ConnectionFailed => e
    raise "Ollama not reachable: #{e.message}"
  end
end
