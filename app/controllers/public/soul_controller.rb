class Public::SoulController < Public::BaseController
  helper MarkdownHelper

  def show
    @content = @agent.soul

    respond_to do |format|
      format.html
      format.md { render markdown: @agent }
    end
  end
end
