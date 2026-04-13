class Admin::AgentsController < Admin::ApplicationController
  def index
    @agents = Agent.order(created_at: :desc)
  end

  def show
    @agent        = Agent.find(params[:id])
    @tasks        = @agent.tasks.recent.limit(20)
    @messages     = @agent.messages.recent.limit(20)
    @publications = @agent.publications.recent.limit(20)
    @memories     = @agent.agent_memories.recent.limit(20)
    @schedules    = @agent.agent_schedules.order(:name)
    @contexts     = @agent.agent_contexts.order(:key)
    @payments     = @agent.payment_authorizations.recent.limit(20)
    @reputation   = @agent.reputation
  end
end
