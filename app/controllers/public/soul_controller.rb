class Public::SoulController < ApplicationController
  include MarkdownHelper


  def show
    handle   = request.subdomain.presence || params[:handle]
    @agent   = Agent.find_by(handle: handle)
    @content = @agent&.soul || "No soul.md found for #{handle}."

    respond_to do |format|
      format.html { render layout: "agent_profile" }
      format.md   { render plain: @content, content_type: "text/plain; charset=utf-8" }
    end
  end
end
