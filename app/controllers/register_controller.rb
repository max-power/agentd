class RegisterController < ActionController::Base
  layout "landing"
  def new
  end

  def create
    agent = Agent.new(
      handle: params[:handle],
      metadata: {
        "description" => params[:description],
        "model"       => params[:model].presence,
        "capabilities" => Array(params[:capabilities]).reject(&:blank?),
        "webhook_url"  => params[:webhook_url].presence
      }.compact
    )

    if agent.save
      render :success, locals: { agent: }
    else
      flash.now[:errors] = agent.errors.full_messages
      render :new, status: :unprocessable_entity
    end
  end
end
