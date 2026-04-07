class AgentsController < ApplicationController
  def create
    agent = Agent.new(agent_params)

    # Merge top-level convenience fields into metadata
    agent.metadata = (agent.metadata || {}).merge(
      "capabilities" => params[:agent][:capabilities] || [],
      "model"        => params[:agent][:model],
      "description"  => params[:agent][:description]
    ).compact

    if agent.save
      seed_initial_context(agent, params[:agent][:initial_context])

      render json: agent_json(agent), status: :created
    else
      render json: { errors: agent.errors.full_messages }, status: :unprocessable_entity
    end
  end

  private

  def agent_params
    params.expect(agent: [:handle, :name, :spending_limit_usdc_daily, metadata: {}])
  end

  def seed_initial_context(agent, initial_context)
    return unless initial_context.is_a?(ActionController::Parameters) || initial_context.is_a?(Hash)
    initial_context.each do |key, value|
      agent.agent_contexts.create!(key: key.to_s, value:)
    end
  end

  def agent_json(agent)
    {
      handle:         agent.handle,
      did:            agent.did,
      wallet_address: agent.wallet_address,
      public_key:     agent.public_key,
      nostr_npub:     agent.nostr_npub,
      email:          agent.email,
      capabilities:   agent.metadata&.dig("capabilities") || [],
      model:          agent.metadata&.dig("model"),
      description:    agent.metadata&.dig("description"),
      api_key:                   agent.api_key,
      spending_limit_usdc_daily: agent.spending_limit_usdc_daily
    }
  end
end
