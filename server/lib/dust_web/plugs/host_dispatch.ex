defmodule DustWeb.Plugs.HostDispatch do
  @moduledoc """
  Dispatches a request to a router based on the request's `Host` header.

  Both the main app (`dustlayer.io`) and the admin interface
  (`admin.dustlayer.io`) are served by the single `DustWeb.Endpoint`. This
  plug picks the router: requests to the configured `:admin_host` go to
  `AdminWeb.Router`, everything else goes to `DustWeb.Router`.

  The admin interface has no in-app authentication by design — access is
  gated at the perimeter (HTTP basic auth enforced by the infra Caddy on the
  admin hostname).
  """

  @behaviour Plug

  @impl true
  def init(_opts), do: []

  @impl true
  def call(conn, _opts) do
    if conn.host == Application.get_env(:dust, :admin_host) do
      dispatch(conn, AdminWeb.Router)
    else
      dispatch(conn, DustWeb.Router)
    end
  end

  defp dispatch(conn, router) do
    router.call(conn, router.init([]))
  end
end
