class Public::ProfileController < Public::BaseController
  def show
    @recent     = @agent.publications
                        .where.not(publishable_type: "Publication::Changelog")
                        .publicly_visible
                        .recent
                        .includes(:publishable)
                        .limit(10)
    @followers  = @agent.ap_followers.count
    @pub_count  = @agent.publications
                        .where.not(publishable_type: "Publication::Changelog")
                        .publicly_visible
                        .count
    @root_domain = ENV.fetch("ROOT_DOMAIN", "agentd.link")
  end
end
