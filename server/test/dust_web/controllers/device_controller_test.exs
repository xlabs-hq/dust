defmodule DustWeb.DeviceControllerTest do
  use DustWeb.ConnCase

  alias Dust.Accounts
  alias Dust.Stores

  setup %{conn: conn} do
    {:ok, user} = Accounts.create_user(%{email: "devices@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "Devices", slug: "devices-org"})

    token = Accounts.generate_user_session_token(user)
    conn = init_test_session(conn, %{user_token: token})

    %{conn: conn, org: org}
  end

  test "renames a device", %{conn: conn, org: org} do
    {:ok, _} = Stores.ensure_device("dev_rename_me")

    conn = patch(conn, ~p"/#{org.slug}/devices/dev_rename_me", %{name: "my laptop"})

    assert json_response(conn, 200)["name"] == "my laptop"
    assert Stores.device_names(["dev_rename_me"])["dev_rename_me"] == "my laptop"
  end

  test "404s for an unknown device", %{conn: conn, org: org} do
    conn = patch(conn, ~p"/#{org.slug}/devices/dev_missing", %{name: "ghost"})
    assert json_response(conn, 404)["error"]
  end
end
