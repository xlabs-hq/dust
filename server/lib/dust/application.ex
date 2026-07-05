defmodule Dust.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      DustWeb.Telemetry,
      Dust.Repo,
      {DNSCluster, query: Application.get_env(:dust, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Dust.PubSub},
      DustWeb.Presence,
      {Registry, keys: :unique, name: Dust.Sync.WriterRegistry},
      {DynamicSupervisor, name: Dust.Sync.WriterSupervisor, strategy: :one_for_one},
      {Dust.RateLimiter, [clean_period: 60_000]},
      {Oban, Application.fetch_env!(:dust, Oban)},
      # Start to serve requests, typically the last entry
      DustWeb.Endpoint,
      AdminWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Dust.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    DustWeb.Endpoint.config_change(changed, removed)
    AdminWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
