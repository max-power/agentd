class Admin::ApplicationController < ActionController::Base
  http_basic_authenticate_with(
    name:     ENV.fetch("ADMIN_USERNAME", "admin"),
    password: Rails.application.credentials.admin_password.presence || "relay"
  )

  helper AvatarHelper
  layout "admin"

  private

  def pagy_stats(scope)
    { total: scope.count }
  end
end
