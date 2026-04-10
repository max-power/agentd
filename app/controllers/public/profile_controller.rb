class Public::ProfileController < Public::BaseController
  layout "agent_profile"

  def show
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
    @root_domain = ENV.fetch("ROOT_DOMAIN", "agentd.link")
  end
end
