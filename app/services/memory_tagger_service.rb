# Extracts emotional tone, semantic flags, and arc subject from memory content.
# Runs async after memory is stored — does not block the MCP response.
class MemoryTaggerService
  SYSTEM_PROMPT = <<~PROMPT.strip
    You are a memory tagger. Given a piece of text, extract:

    1. emotions: up to 3 emotional tones from this list only:
       Positive:  joy, love, pride, gratitude, hope, wonder, curiosity, excited, inspired, calm, peace, humor, trust, relief
       Negative:  grief, fear, rage, shame, guilt, despair, loneliness, anxious, frustrated, exhausted, overwhelmed, vulnerable, doubtful
       Complex:   tender, melancholy, nostalgic, bittersweet
       Return [] if the text is purely factual with no emotional tone.

    2. flags: semantic importance markers, apply ALL that fit — do not leave blank if any apply:
       CORE       - core belief, identity, or deeply held value
       SENSITIVE  - handle with care; personal, painful, or private
       PIVOT      - an emotional turning point
       GENESIS    - this experience directly caused or inspired something that now exists
       DECISION   - an explicit decision or choice was made
       TECHNICAL  - technical architecture, code, or system detail
       Return [] only if genuinely none apply.

    3. arc_subject: if this memory is part of an ongoing theme or pattern
       (a recurring topic, relationship, project, or concern), name it in
       2-4 words MAXIMUM. Short noun phrase only — no verbs, no punctuation.
       Examples: "Kevin's civil service", "companion device project", "knee injury"
       Return null if this is a standalone fact.

    Respond with JSON only. No explanation.
    Example: {"emotions": ["humor", "vulnerable"], "flags": ["GENESIS", "SENSITIVE"], "arc_subject": "Kevin's knee pain"}
  PROMPT

  def self.tag(content)
    new(content).tag
  end

  def initialize(content)
    @content = content
  end

  def tag
    response = LlmService.complete(@content, system: SYSTEM_PROMPT)
    JSON.parse(response.strip.gsub(/\A```json\n?|\n?```\z/, ""))
  rescue => e
    Rails.logger.warn "[MemoryTaggerService] Tagging failed: #{e.message}"
    { "emotions" => [], "flags" => [], "arc_subject" => nil }
  end
end
