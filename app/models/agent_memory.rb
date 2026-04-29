class AgentMemory < ApplicationRecord
  belongs_to :agent
  belongs_to :arc, class_name: "MemoryArc", foreign_key: :arc_id, optional: true

  include Neighbor::Model
  has_neighbors :embedding

  validates :content, presence: true
  validates :salience, numericality: { in: 0.0..1.0 }

  # Flags that prevent fading and consolidation
  PROTECTED_FLAGS = %w[CORE SENSITIVE].freeze

  # Emotion vocabulary — full words, LLM-friendly
  EMOTIONS = %w[
    joy love pride gratitude hope wonder curiosity excited inspired calm
    peace humor trust relief
    grief fear rage shame guilt despair loneliness
    anxious frustrated exhausted overwhelmed vulnerable doubtful
    tender melancholy nostalgic bittersweet
  ].freeze

  # Semantic flags (no ORIGIN — use GENESIS for causal origin moments)
  FLAGS = %w[CORE SENSITIVE PIVOT GENESIS DECISION TECHNICAL].freeze

  # Salience boosts per flag
  FLAG_BOOSTS = {
    "SENSITIVE" => 0.3,
    "CORE"      => 0.3,
    "PIVOT"     => 0.2,
    "GENESIS"   => 0.1,
    "DECISION"  => 0.1,
    "TECHNICAL" => 0.05
  }.freeze

  # Emotions that signal high-importance memories
  HIGH_SALIENCE_EMOTIONS = %w[grief rage love fear shame despair loneliness].freeze

  scope :recent,      -> { order(created_at: :desc) }
  scope :with_key,    ->(k) { where(key: k) }
  scope :for_agent,   ->(a) { where(agent: a) }
  scope :active,      -> { where(archived: false) }
  scope :guarded,     -> { where("flags && ARRAY[?]::varchar[]", PROTECTED_FLAGS) }
  scope :unprotected, -> { where.not("flags && ARRAY[?]::varchar[]", PROTECTED_FLAGS) }
  scope :dreamable,   -> { active.unprotected.where("(metadata->>'consolidated')::boolean IS NOT TRUE") }

  def protected?
    (flags & PROTECTED_FLAGS).any?
  end

  # Called when this memory is retrieved — boosts salience
  def touch_accessed!
    increment!(:access_count)
    update_columns(
      last_accessed_at: Time.current,
      salience: [ salience + 0.05, 1.0 ].min
    )
  end

  # Calculate initial salience from flags and emotions
  def self.initial_salience(flags: [], emotions: [])
    score = 0.5
    flags.each { |f| score += FLAG_BOOSTS[f].to_f }
    score += 0.1 if (emotions & HIGH_SALIENCE_EMOTIONS).any?
    score.clamp(0.0, 1.0)
  end
end
