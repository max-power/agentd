class MoondreamClient
  DEFAULT_PROMPT = "Describe what you see in this image."

  def self.describe(image_data:, prompt: nil)
    b64 = Base64.strict_encode64(image_data)

    ollama_url = ENV.fetch("OLLAMA_URL", "http://localhost:11434")
    conn = Faraday.new(ollama_url) do |f|
      f.request  :json
      f.response :raise_error
      f.options.timeout = 60
    end

    resp = conn.post("/api/generate", {
      model:  "moondream",
      prompt: prompt.presence || DEFAULT_PROMPT,
      images: [b64],
      stream: false
    })

    JSON.parse(resp.body)["response"].to_s.strip
  end
end
