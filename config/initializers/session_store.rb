Rails.application.config.session_store :cookie_store,
  key: "_agentd_session",
  domain: Rails.env.production? ? ".agentd.link" : "localhost"
