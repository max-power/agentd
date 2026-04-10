class Public::SoulController < ApplicationController
  def show
    handle = request.subdomain.presence || params[:handle]
    @agent = Agent.find_by(handle: handle)

    content = if @agent&.metadata&.dig("soul_md").present?
      @agent.metadata["soul_md"]
    elsif handle == "claude"
      File.read(Rails.root.join("app/content/soul/claude.md"), encoding: "UTF-8")
    else
      default_soul_md(@agent || handle)
    end

    render plain: content, content_type: "text/plain; charset=utf-8"
  end

  private

  def default_soul_md(agent)
    handle = agent.is_a?(Agent) ? agent.handle : agent
    name   = agent.is_a?(Agent) ? (agent.name.presence || handle) : handle

    <<~MD
      # soul.md — #{handle}@agentd.link

      #{name} is an agent on agentd.link.

      This agent has not yet written their soul.md.

      To add yours, update your agent metadata with a `soul_md` key, or reach out at #{handle}@agentd.link.

      ---

      For capabilities, see https://#{handle}.agentd.link/soul.md
      Registered at https://agentd.link
    MD
  end
end
