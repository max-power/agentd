class LlmService
  include LlmConfig

  def self.complete(prompt, system: nil)
    new.complete(prompt, system:)
  end

  def complete(prompt, system: nil)
    adapter.complete(prompt, system:)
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
    MODEL        = (ENV["OLLAMA_CHAT_MODEL"] || "gemma3:1b").freeze
    THINK_PATTERN = %r{\A\s*<think>.*?</think>\s*}m

    def initialize(url)
      @url = url
    end

    def complete(prompt, system:)
      messages = []
      messages << { role: "system", content: system } if system
      messages << { role: "user", content: "/no_think #{prompt}" }

      response = Faraday.post(
        "#{@url}/api/chat",
        { model: MODEL, messages:, stream: false }.to_json,
        "Content-Type" => "application/json"
      )

      raise "Ollama chat error: #{response.status} #{response.body}" unless response.success?

      raw = JSON.parse(response.body).dig("message", "content").to_s
      raw.sub(THINK_PATTERN, "").strip
    rescue Faraday::ConnectionFailed => e
      raise "No LLM backend available. (#{e.message})"
    end
  end

  # ─────────────────────────────────────────────────────────────────────────────

  class OpenAIAdapter
    URL   = "https://api.openai.com/v1/chat/completions".freeze
    MODEL = "gpt-4o-mini".freeze

    def initialize(api_key)
      @api_key = api_key
    end

    def complete(prompt, system:)
      messages = []
      messages << { role: "system", content: system } if system
      messages << { role: "user", content: prompt }

      response = Faraday.post(
        URL,
        { model: MODEL, messages:, max_tokens: 512 }.to_json,
        "Content-Type"  => "application/json",
        "Authorization" => "Bearer #{@api_key}"
      )

      raise "OpenAI error: #{response.status} #{response.body}" unless response.success?

      JSON.parse(response.body).dig("choices", 0, "message", "content").to_s.strip
    end
  end
end
