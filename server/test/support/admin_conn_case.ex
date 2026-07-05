defmodule AdminWeb.ConnCase do
  @moduledoc """
  Test case for tests that exercise the AdminWeb endpoint.

  Mirrors `DustWeb.ConnCase` but targets `AdminWeb.Router`. The admin surface
  is served by `DustWeb.Endpoint` and selected by request host via
  `DustWeb.Plugs.HostDispatch`, so the conn's host is set to the configured
  `:admin_host`. The admin interface has no application-level authentication
  (access is gated at the perimeter by Cloudflare Access + a Caddy CF-only
  guard on the admin host), so there is no `log_in_user/2` helper here.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      @endpoint DustWeb.Endpoint

      use AdminWeb, :verified_routes

      import Plug.Conn
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest
    end
  end

  setup tags do
    Dust.DataCase.setup_sandbox(tags)
    admin_host = Application.fetch_env!(:dust, :admin_host)
    conn = %{Phoenix.ConnTest.build_conn() | host: admin_host}
    {:ok, conn: conn}
  end
end
