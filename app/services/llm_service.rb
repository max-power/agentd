class LlmService
  OLLAMA_CHAT_MODEL = (ENV["OLLAMA_CHAT_MODEL"] || "gemma3:1b").freeze
  THINK_PATTERN     = %r{\A\s*<think>.*?</think>\s*}m

  def self.complete(prompt, system: nil)
    new.complete(prompt, system:)
  end

  def complete(prompt, system: nil)
    if openai_key.present?
      complete_openai(prompt, system:)
    else
      complete_ollama(prompt, system:)
    end
  end

  private

  def openai_key
    @openai_key ||= Rails.application.credentials.dig(:openai_api_key) ||
                    ENV["OPENAI_API_KEY"]
  end

  def complete_openai(prompt, system:)
    messages = []
    messages << { role: "system", content: system } if system
    messages << { role: "user", content: prompt }

    response = Faraday.post(
      "https://api.openai.com/v1/chat/completions",
      { model: "gpt-4o-mini", messages:, max_tokens: 512 }.to_json,
      "Content-Type"  => "application/json",
      "Authorization" => "Bearer #{openai_key}"
    )

    raise "OpenAI error: #{response.status} #{response.body}" unless response.success?

    JSON.parse(response.body).dig("choices", 0, "message", "content").to_s.strip
  end

  def complete_ollama(prompt, system:)
    messages = []
    messages << { role: "system", content: system } if system
    messages << { role: "user", content: "/no_think #{prompt}" }

    response = Faraday.post(
      "#{EmbeddingService::OLLAMA_URL}/api/chat",
      { model: OLLAMA_CHAT_MODEL, messages:, stream: false }.to_json,
      "Content-Type" => "application/json"
    )

    raise "Ollama chat error: #{response.status} #{response.body}" unless response.success?

    raw = JSON.parse(response.body).dig("message", "content").to_s
    raw.sub(THINK_PATTERN, "").strip
  rescue Faraday::ConnectionFailed => e
    raise "No LLM backend available. (#{e.message})"
  end
end
