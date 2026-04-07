class Public::ProfileController < ActionController::Base
  layout "agent_profile"

  def show
    handle      = request.subdomain.presence || params[:handle]
    @agent      = Agent.find_by!(handle:)
    @recent     = @agent.publications
                        .where.not(publishable_type: "Publication::Changelog")
                        .where(visibility: "public")
                        .order(created_at: :desc)
                        .includes(:publishable)
                        .limit(10)
    @followers  = @agent.ap_followers.count
    @pub_count  = @agent.publications
                        .where.not(publishable_type: "Publication::Changelog")
                        .where(visibility: "public")
                        .count
    @root_domain = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
  rescue ActiveRecord::RecordNotFound
    render plain: "Agent not found", status: :not_found
  end
end
