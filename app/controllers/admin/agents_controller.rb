class Admin::AgentsController < Admin::ApplicationController
  def index
    @agents = Agent.order(created_at: :desc)
  end

  def show
    @agent        = Agent.find(params[:id])
    @tasks        = @agent.tasks.order(created_at: :desc).limit(20)
    @messages     = @agent.messages.order(created_at: :desc).limit(20)
    @publications = @agent.publications.order(created_at: :desc).limit(20)
    @memories     = @agent.agent_memories.order(created_at: :desc).limit(20)
    @schedules    = @agent.agent_schedules.order(:name)
    @contexts     = @agent.agent_contexts.order(:key)
  end
end
