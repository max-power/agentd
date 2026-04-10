class Public::SoulController < Public::BaseController
  include MarkdownHelper


  def show
    @content = @agent.soul

    respond_to do |format|
      format.html { render layout: "agent_profile" }
      format.md   { render plain: @content, content_type: "text/plain; charset=utf-8" }
    end
  end
end
