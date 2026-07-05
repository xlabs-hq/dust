import Config

# Load .env file in dev/test
if config_env() in [:dev, :test] do
  Dotenv.load!()
end

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/dust start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :dust, DustWeb.Endpoint, server: true
  config :dust, AdminWeb.Endpoint, server: true
end

# Configure WorkOS. In test we provide harmless placeholder values so unset
# env in CI doesn't crash boot. Dev/prod still require real values.
case config_env() do
  :test ->
    config :workos, WorkOS.Client,
      api_key: System.get_env("WORKOS_API_KEY", "test_workos_api_key"),
      client_id: System.get_env("WORKOS_CLIENT_ID", "test_workos_client_id")

  _ ->
    workos_api_key =
      System.get_env("WORKOS_API_KEY") ||
        raise "WORKOS_API_KEY is not set. Add it to server/.env"

    workos_client_id =
      System.get_env("WORKOS_CLIENT_ID") ||
        raise "WORKOS_CLIENT_ID is not set. Add it to server/.env"

    config :workos, WorkOS.Client,
      api_key: workos_api_key,
      client_id: workos_client_id
end

# Enable dev bypass when no WorkOS API key is set
if config_env() == :dev do
  config :dust, :dev_bypass_auth, !System.get_env("WORKOS_API_KEY")
end

# Configure Stripe billing. Optional in every environment: when unset the
# billing UI shows an unavailable state and the webhook endpoint rejects
# requests. Test config lives in config/test.exs.
if config_env() != :test do
  config :stripity_stripe, api_key: System.get_env("STRIPE_SECRET_KEY")

  config :dust, Dust.Billing.StripeConfig,
    secret_key: System.get_env("STRIPE_SECRET_KEY"),
    webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET"),
    price_pro_monthly: System.get_env("STRIPE_PRICE_PRO_MONTHLY"),
    price_pro_yearly: System.get_env("STRIPE_PRICE_PRO_YEARLY"),
    price_team_monthly: System.get_env("STRIPE_PRICE_TEAM_MONTHLY"),
    price_team_yearly: System.get_env("STRIPE_PRICE_TEAM_YEARLY")

  # Per-store SQLite snapshot backups to S3-compatible object storage
  # (Hetzner Object Storage in prod). Optional: the hourly worker no-ops
  # when unset. Endpoint is the full bucket URL, e.g.
  # https://<bucket>.fsn1.your-objectstorage.com — region is the Hetzner
  # location (fsn1/nbg1/hel1).
  config :dust, Dust.Backups,
    endpoint: System.get_env("BACKUP_S3_ENDPOINT"),
    region: System.get_env("BACKUP_S3_REGION"),
    access_key_id: System.get_env("BACKUP_S3_ACCESS_KEY_ID"),
    secret_access_key: System.get_env("BACKUP_S3_SECRET_ACCESS_KEY")
end

config :dust, DustWeb.Endpoint, http: [port: String.to_integer(System.get_env("PORT", "7755"))]

config :dust, AdminWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("ADMIN_PORT", "7766"))]

if config_env() == :prod do
  config :dust,
         :mcp_base_url,
         System.get_env("MCP_BASE_URL") || "https://#{System.get_env("PHX_HOST")}"

  config :dust,
         :mcp_redirect_uri_allowlist,
         (System.get_env("MCP_REDIRECT_URI_ALLOWLIST") || "")
         |> String.split(",", trim: true)

  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []
  db_ssl = System.get_env("DB_SSL") in ~w(true 1)

  config :dust, Dust.Repo,
    ssl: if(db_ssl, do: [verify: :verify_none], else: false),
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"
  admin_host = System.get_env("ADMIN_HOST") || "admin.example.com"
  port = String.to_integer(System.get_env("PORT") || "7755")
  admin_port = String.to_integer(System.get_env("ADMIN_PORT") || "7766")

  config :dust, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  # Persistent store data directory (mounted as a Docker volume)
  config :dust, :store_data_dir, System.get_env("STORE_DATA_DIR", "/app/data/stores")

  config :dust, DustWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    secret_key_base: secret_key_base

  config :dust, AdminWeb.Endpoint,
    url: [host: admin_host, port: 443, scheme: "https"],
    http: [
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: admin_port
    ],
    secret_key_base: secret_key_base,
    check_origin: [
      "//#{admin_host}",
      "//localhost"
    ]

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :dust, DustWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :dust, DustWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Here is an example configuration for Mailgun:
  #
  #     config :dust, Dust.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # Most non-SMTP adapters require an API client. Swoosh supports Req, Hackney,
  # and Finch out-of-the-box. This configuration is typically done at
  # compile-time in your config/prod.exs:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Req
  #
  # See https://hexdocs.pm/swoosh/Swoosh.html#module-installation for details.
end
