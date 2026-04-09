Rails.application.config.session_store :cookie_store,
  key: "_agentd_session",
  domain: :all,
  tld_length: 1
