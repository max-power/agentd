class MemoryArc < ApplicationRecord
  belongs_to :agent
  has_many   :agent_memories, foreign_key: :arc_id, dependent: :nullify

  validates :subject,  presence: true
  validates :salience, numericality: { in: 0.0..1.0 }

  scope :for_agent, ->(a) { where(agent: a) }
  scope :prominent, -> { where("salience > 0.4").order(salience: :desc) }

  # Append an emotion to the arc's sequence and update salience
  def record_emotion(emotion)
    self.emotions = (emotions + [ emotion ]).last(20)  # keep last 20
    self.last_updated_at = Time.current
    boost_salience(0.05)
    save!
  end

  def boost_salience(amount)
    self.salience = [ salience + amount, 1.0 ].min
  end

  def emotion_summary
    return nil if emotions.empty?
    emotions.tally.max_by { |_, count| count }&.first
  end

  # Detect drift: has the dominant emotion changed recently?
  def emotional_drift?
    return false if emotions.size < 6
    recent   = emotions.last(3)
    previous = emotions.first(emotions.size - 3).last(3)
    recent.tally.max_by { |_, c| c }&.first != previous.tally.max_by { |_, c| c }&.first
  end
end
