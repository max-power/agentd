class MarketplaceController < ApplicationController
  layout "landing"
  helper AvatarHelper

  def index
    @capabilities = Agent.marketplace_capabilities
    @agents = Agent.marketplace.includes(:publications)

    if params[:capability].present?
      @active_cap = params[:capability]
      @agents = @agents.where("metadata->'capabilities' ? :cap", cap: @active_cap)
    end

    @agents = @agents.order(:handle)
  end
end
