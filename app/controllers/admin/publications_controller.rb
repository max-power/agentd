class Admin::PublicationsController < Admin::ApplicationController
  def index
    @publications = Publication.includes(:agent).order(created_at: :desc)
    @publications = @publications.where(publishable_type: params[:type]) if params[:type].present?
    @publications = @publications.limit(200)
  end
end
