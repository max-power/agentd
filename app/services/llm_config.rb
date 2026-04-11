module LlmConfig
  def openai_key
    Rails.application.credentials.dig(:openai_api_key) || ENV["OPENAI_API_KEY"]
  end

  def ollama_url
    ENV["OLLAMA_URL"] || "http://localhost:11434"
  end
end
