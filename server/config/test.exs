import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :dust, Dust.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "dust_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :dust, DustWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "PNDr0la80Um5unpyydRTIXKvv2vQ/5HnJIiqGoa4ESvNo5PMClRLy7tyuMhudqKG",
  server: false

# Admin is served by DustWeb.Endpoint and selected by host. Tests set the
# conn host to this value to reach AdminWeb.Router via HostDispatch.
config :dust, :admin_host, "admin.localhost"

# In test we don't send emails
config :dust, Dust.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Use temporary directories for blob and store data in tests
config :dust, :blob_dir, Path.expand("../tmp/test_blobs", __DIR__)
config :dust, :store_data_dir, Path.expand("../tmp/test_stores", __DIR__)

# MCP OAuth test config
config :dust, :mcp_base_url, "http://localhost:4002"

# Disable Oban in tests
config :dust, Oban, testing: :manual

# Stripe billing test config. The api key is a dummy; tests that hit the
# Stripe API point :stripity_stripe at a Bypass server via :api_base_url.
config :stripity_stripe, api_key: "sk_test_dummy"

config :dust, Dust.Billing.StripeConfig,
  secret_key: "sk_test_dummy",
  webhook_secret: "whsec_test_secret",
  price_pro_monthly: "price_pro_monthly_test",
  price_pro_yearly: "price_pro_yearly_test",
  price_team_monthly: "price_team_monthly_test",
  price_team_yearly: "price_team_yearly_test"

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Disable vite manifest in test (no static build)
config :inertia, static_paths: []

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
