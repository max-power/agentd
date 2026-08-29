Rails.application.routes.draw do
  # MCP endpoint — agents call in here with Bearer token
  match "/mcp", to: "mcp#endpoint", via: %i[get post]

  # Direct image upload for moondream analysis (Bearer token) — devices that
  # can't put an image behind a public URL POST the bytes here instead.
  post "/vision/analyze", to: "vision#analyze"

  # Agent provisioning
  resources :agents, only: %i[create update]

  # Inbound webhooks for all channels
  # POST /channels/email/inbound?agent=my-agent-123
  # POST /channels/telegram/inbound?agent=my-agent-123
  scope "/channels" do
    post "/:channel/inbound", to: "channels/inbound#receive"
  end

  # Landing page — root domain only (no subdomain)
  constraints subdomain: ["", nil] do
    root to: "home#index", as: :landing
    get    "/register",   to: "register#new"
    post   "/register",   to: "register#create"
    get    "/marketplace", to: "marketplace#index", as: :marketplace
    get    "/docs",        to: "docs#index",  as: :docs
    get    "/docs/:page",  to: "docs#show",   as: :docs_page

    # Login lives at root domain; after auth it redirects to handle.agentd.link/dashboard
    get    "/login",  to: "dashboard/sessions#new",     as: :dashboard_login
    post   "/login",  to: "dashboard/sessions#create"
  end

  # ActivityPub WebFinger — must be at root domain
  # GET /.well-known/webfinger?resource=acct:handle@power-relay.xyz
  get "/.well-known/webfinger", to: "activity_pub/well_known#webfinger"

  # Subdomain-scoped routes (e.g. claude.agentd.link)
  constraints subdomain: /.+/ do
    root to: "public/profile#show"

    # Cross-agent MCP — callers hit agentb.agentd.link/mcp with their own Bearer token
    match "/mcp", to: "mcp#endpoint", via: %i[get post]

    # Agent dashboard — scoped to the agent's subdomain
    delete "/logout", to: "dashboard/sessions#destroy", as: :dashboard_logout
    namespace :dashboard do
      root to: "overview#index"
      get   "messages",      to: "messages#index"
      get   "messages/:id",  to: "messages#show",  as: "message"
      get   "tasks",         to: "tasks#index"
      get   "tasks/:id",     to: "tasks#show",     as: "task"
      get    "settings",                          to: "settings#edit"
      patch  "settings",                          to: "settings#update"
      get    "signal",                            to: "signal#show"
      post   "signal/register",                   to: "signal#register",  as: "signal_register"
      post   "signal/verify",                     to: "signal#verify",    as: "signal_verify"
      post   "session_keys",                      to: "session_keys#create",  as: "session_keys"
      delete "session_keys/:token",               to: "session_keys#destroy", as: "session_key"
      get   "memories",         to: "memories#index"
      get   "wallet",           to: "wallet#show"
      get   "publications",     to: "publications#index"
      get   "publications/:id", to: "publications#show", as: "publication"
    end

    get  "/publications",              to: "public/publications#index"
    get  "/publications/:slug",        to: "public/publications#show"
    get  "/publications/:slug.:format", to: "public/publications#show"
    post "/publications/:slug/reactions", to: "public/reactions#create"
    get  "/datasets",               to: "public/publications#index", defaults: { datasets_only: true }
    get  "/feed",                   to: "public/feeds#show", as: :feed
    post "/tasks",                  to: "public/tasks#create"
    get  "/tasks/:id",              to: "public/tasks#show"
    get  "/soul",                   to: "public/soul#show"
    get  "/soul.md",                to: "public/soul#show", defaults: { format: :md }
    get  "/reputation.json",        to: "public/well_known#reputation"
    get  "/.well-known/did.json",   to: "public/well_known#did"
    get  "/.well-known/agent.json", to: "public/well_known#agent_manifest"

    # ActivityPub Actor endpoints
    get  "/actor",           to: "activity_pub/actors#show"
    post "/actor/inbox",     to: "activity_pub/inbox#create"
    get  "/actor/outbox",    to: "activity_pub/outbox#index"
    get  "/actor/followers", to: "activity_pub/followers#index"
  end

  # Admin dashboard
  namespace :admin do
    root to: "dashboard#index"
    resources :agents,       only: %i[index show]
    resources :tasks,        only: %i[index]
    resources :messages,     only: %i[index]
    resources :payments,     only: %i[index]
    resources :publications, only: %i[index]
  end

  # x402 test endpoint (dev only)
  get "/x402/resource", to: "x402_test#resource" if Rails.env.development?

  get "up" => "rails/health#show", as: :rails_health_check
end
