defmodule Dust.MixProject do
  use Mix.Project

  def project do
    [
      app: :dust,
      version: "0.1.0",
      elixir: "~> 1.15",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      listeners: [Phoenix.CodeReloader]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {Dust.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      # Core Phoenix
      {:phoenix, "~> 1.8"},
      {:phoenix_ecto, "~> 4.5"},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_view, "~> 1.1"},
      {:phoenix_live_dashboard, "~> 0.8"},
      {:bandit, "~> 1.5"},

      # Vite + Inertia
      {:phoenix_vite, "~> 0.4"},
      {:bun, "~> 1.6", runtime: Mix.env() == :dev},
      {:inertia, "~> 2.0"},

      # Auth
      {:workos, "~> 2.0"},
      {:req, "~> 0.5"},

      # Billing
      {:stripity_stripe, "~> 3.3"},
      {:bypass, "~> 2.1", only: :test},

      # Authorization
      {:let_me, "~> 2.0"},

      # Background jobs
      {:oban, "~> 2.18"},
      {:oban_web, "~> 2.12"},

      # Rate limiting
      {:hammer, "~> 7.3"},

      # Per-store SQLite
      {:exqlite, "~> 0.27"},

      # MessagePack serialization (WebSocket)
      {:msgpax, "~> 2.4"},

      # Encryption (for token storage)
      {:cloak_ecto, "~> 1.3"},
      {:cloak, "~> 1.1"},

      # MCP
      {:gen_mcp, "~> 0.10"},

      # Protocol (shared with SDK)
      {:dust_protocol, path: "../protocol/elixir"},

      # Mailer
      {:swoosh, "~> 1.16"},

      # Dev/Test
      {:tidewave, "~> 0.5", only: :dev},
      {:dotenv, "~> 3.0", only: [:dev, :test]},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:gettext, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:dns_cluster, "~> 0.2.0"},
      {:oaskit, "~> 0.12"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"],
      "assets.setup": ["bun.install --if-missing", "bun assets install"],
      "assets.build": ["bun vite build"],
      "assets.deploy": [
        "bun vite build",
        "phx.digest"
      ],
      precommit: ["compile --warnings-as-errors", "deps.unlock --unused", "format", "test"]
    ]
  end
end
