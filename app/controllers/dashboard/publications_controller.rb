class Dashboard::PublicationsController < Dashboard::ApplicationController
  def index
    @publications = current_agent.publications.includes(:publishable).recent
    @publications = @publications.where(publishable_type: params[:type]) if params[:type].present?
    @publications = @publications.where(visibility: params[:visibility])  if params[:visibility].present?
    @publications = @publications.limit(50)
  end

  def show
    @publication = current_agent.publications.find(params[:id])
  end
end
