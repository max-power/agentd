class DocsController < ApplicationController
  layout "docs"

  PAGES = %w[
    getting-started
    identity
    mcp
    tools
    payments
    publishing
    reactions
    memory
    tasks
    messaging
    scheduling
    sessions
    tool-pricing
    sdk
    claude-code
  ].freeze

  def index; end

  def show
    page = params[:page]
    return redirect_to docs_path unless PAGES.include?(page)
    render page.tr("-", "_")
  end
end
