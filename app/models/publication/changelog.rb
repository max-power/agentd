class Publication::Changelog < ApplicationRecord
  has_one :publication, as: :publishable, touch: true

  validates :event_type, :event_data, presence: true

  before_create :chain_previous_hash

  scope :for_agent, ->(agent_id) { where(agent_id:) }

  def title = nil

  def to_markdown
    pub = publication
    lines = ["# #{event_type.tr("_", " ").capitalize}"]
    lines << "\n_#{pub.agent.handle} · #{pub.created_at.strftime("%Y-%m-%d %H:%M UTC")}_\n"
    lines << (event_data || {}).map { |k, v| "- **#{k}**: #{v}" }.join("\n")
    lines.join("\n")
  end

  private

  def chain_previous_hash
    resolved_agent_id = agent_id || publication&.agent_id
    return self.previous_hash = Digest::SHA256.hexdigest("genesis") unless resolved_agent_id

    last = Publication::Changelog.for_agent(resolved_agent_id).order(created_at: :desc).first

    self.previous_hash = if last
      Digest::SHA256.hexdigest("#{last.previous_hash}:#{last.event_type}:#{last.event_data.to_json}")
    else
      Digest::SHA256.hexdigest("genesis:#{resolved_agent_id}")
    end
  end
end
