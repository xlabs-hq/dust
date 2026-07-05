defmodule DustWeb.Plugs.HostDispatchTest do
  @moduledoc """
  Both the main app and the admin interface are served by the single
  `DustWeb.Endpoint`; `DustWeb.Plugs.HostDispatch` picks the router by request
  host. These tests exercise that dispatch end-to-end through the endpoint.
  """
  use DustWeb.ConnCase, async: true

  @admin_host Application.compile_env!(:dust, :admin_host)

  defp admin_conn(conn), do: %{conn | host: @admin_host}

  test "main host routes to DustWeb.Router", %{conn: conn} do
    # Default build_conn host is not the admin host, so it hits the main router.
    conn = get(conn, "/healthz")
    assert conn.status == 200
  end

  test "admin host routes to AdminWeb.Router", %{conn: conn} do
    conn = get(admin_conn(conn), "/orgs")
    assert html_response(conn, 200)
  end

  test "main-router path 404s on the admin host", %{conn: conn} do
    # /healthz exists only in DustWeb.Router; the admin router has no match.
    conn = get(admin_conn(conn), "/healthz")
    assert conn.status == 404
  end

  test "admin-router path 404s on the main host", %{conn: conn} do
    # /orgs/:id is an admin route; the main router 404s this path (its /:org
    # catch-all has no such sub-route).
    conn = get(conn, "/orgs/nonexistent")
    assert conn.status == 404
  end
end
