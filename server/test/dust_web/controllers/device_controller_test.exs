defmodule DustWeb.DeviceControllerTest do
  # async: false — tracks presence on the shared Presence server.
  use DustWeb.ConnCase, async: false

  alias Dust.Accounts
  alias Dust.Stores

  setup %{conn: conn} do
    {:ok, user} = Accounts.create_user(%{email: "devices@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "Devices", slug: "devices-org"})

    {:ok, store} = Stores.create_store(org, %{name: "renaming"})
    token = Accounts.generate_user_session_token(user)
    conn = init_test_session(conn, %{user_token: token})

    %{conn: conn, org: org, store: store}
  end

  defp connect_device(store_id, device_id) do
    # Devices are only renameable while connected to one of the org's
    # stores; simulate the connection by tracking presence directly.
    :ok = DustWeb.Presence.track_device(self(), store_id, device_id)
  end

  test "renames a device connected to the org", %{conn: conn, org: org, store: store} do
    {:ok, _} = Stores.ensure_device("dev_rename_me")
    connect_device(store.id, "dev_rename_me")

    conn = patch(conn, ~p"/#{org.slug}/devices/dev_rename_me", %{name: "my laptop"})

    assert json_response(conn, 200)["name"] == "my laptop"
    assert Stores.device_names(["dev_rename_me"])["dev_rename_me"] == "my laptop"
  end

  test "rejects renaming a device not connected to the org", %{conn: conn, org: org} do
    {:ok, _} = Stores.ensure_device("dev_elsewhere")

    conn = patch(conn, ~p"/#{org.slug}/devices/dev_elsewhere", %{name: "hijack"})

    assert json_response(conn, 404)["error"]
    assert Stores.device_names(["dev_elsewhere"])["dev_elsewhere"] == nil
  end

  test "rejects renaming a device connected only to another org", %{conn: conn, org: org} do
    {:ok, other_user} = Accounts.create_user(%{email: "other-devices@example.com"})

    {:ok, other_org} =
      Accounts.create_organization_with_owner(other_user, %{
        name: "Other",
        slug: "other-devices-org"
      })

    {:ok, other_store} = Stores.create_store(other_org, %{name: "theirs"})
    {:ok, _} = Stores.ensure_device("dev_foreign")
    connect_device(other_store.id, "dev_foreign")

    conn = patch(conn, ~p"/#{org.slug}/devices/dev_foreign", %{name: "hijack"})

    assert json_response(conn, 404)["error"]
  end

  test "404s for an unknown device", %{conn: conn, org: org} do
    conn = patch(conn, ~p"/#{org.slug}/devices/dev_missing", %{name: "ghost"})
    assert json_response(conn, 404)["error"]
  end
end
