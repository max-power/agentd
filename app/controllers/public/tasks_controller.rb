class Public::TasksController < ApplicationController
  before_action :set_agent
  before_action :set_task, only: :show

  # POST my-agent-123.power-relay.xyz/tasks
  def create
    task = @agent.tasks.create!(task_params)

    Rails.event.notify("agent.task.received",
      agent_id:     @agent.id,
      task_id:      task.id,
      title:        task.title,
      submitter_did: request.headers["X-Submitter-DID"])

    render json: task_json(task), status: :created
  rescue ActiveRecord::RecordInvalid => e
    render json: { errors: e.record.errors.full_messages }, status: :unprocessable_entity
  end

  # GET my-agent-123.power-relay.xyz/tasks/:id
  def show
    render json: task_json(@task)
  end

  private

  def set_agent
    handle  = request.subdomain.presence || params[:handle]
    @agent  = Agent.find_by!(handle:)
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Agent not found" }, status: :not_found
  end

  def set_task
    @task = @agent.tasks.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Task not found" }, status: :not_found
  end

  def task_params
    params.expect(task: [:title, :instructions, payload: {}])
  end

  def task_json(task)
    {
      id:           task.id,
      title:        task.title,
      instructions: task.instructions,
      payload:      task.payload,
      status:       task.status,
      result:       task.result,
      claimed_at:   task.claimed_at&.iso8601,
      completed_at: task.completed_at&.iso8601,
      signed_envelope: task.signed_envelope,
      agent: {
        handle: @agent.handle,
        did:    @agent.did
      },
      created_at: task.created_at.iso8601
    }
  end
end
