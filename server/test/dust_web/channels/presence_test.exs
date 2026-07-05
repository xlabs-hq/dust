defmodule DustWeb.PresenceTest do
  use Dust.DataCase, async: false

  import Phoenix.ChannelTest

  alias Dust.Accounts
  alias Dust.Stores
  alias DustWeb.Presence

  @endpoint DustWeb.Endpoint

  setup do
    {:ok, user} = Accounts.create_user(%{email: "presence@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "Presence", slug: "presence-org"})

    {:ok, store} = Stores.create_store(org, %{name: "watched"})

    {:ok, token} =
      Stores.create_store_token(store, %{
        name: "rw",
        read: true,
        write: true,
        created_by_id: user.id
      })

    {:ok, store_token} = Stores.authenticate_token(token.raw_token)

    %{user: user, org: org, store: store, store_token: store_token}
  end

  test "joining the store channel tracks the device on both topics", ctx do
    socket =
      socket(DustWeb.StoreSocket, "test", %{
        store_token: ctx.store_token,
        device_id: "dev_presence_1",
        capver: 1
      })

    {:ok, _reply, channel_socket} =
      subscribe_and_join(socket, DustWeb.StoreChannel, "store:#{ctx.store.id}", %{
        "last_store_seq" => 0
      })

    # The :track_presence message is processed asynchronously after join.
    _ = :sys.get_state(channel_socket.channel_pid)

    clients = Presence.store_clients(ctx.store.id)
    assert Enum.any?(clients, &(&1.device_id == "dev_presence_1" and &1.kind == "device"))
    assert Presence.connected_count() >= 1
  end

  test "device names are resolved into the client list", ctx do
    {:ok, _device} = Stores.ensure_device("dev_named")
    {:ok, _} = Stores.rename_device("dev_named", "rtsrc worker")

    socket =
      socket(DustWeb.StoreSocket, "test", %{
        store_token: ctx.store_token,
        device_id: "dev_named",
        capver: 1
      })

    {:ok, _reply, channel_socket} =
      subscribe_and_join(socket, DustWeb.StoreChannel, "store:#{ctx.store.id}", %{
        "last_store_seq" => 0
      })

    _ = :sys.get_state(channel_socket.channel_pid)

    clients = Presence.store_clients(ctx.store.id)
    assert Enum.any?(clients, &(&1.name == "rtsrc worker"))
  end

  test "ui channel viewers receive the presence list and are tracked", ctx do
    ui_socket =
      socket(DustWeb.UISocket, "test", %{user_id: ctx.user.id, organization_id: ctx.org.id})

    {:ok, _reply, _socket} =
      subscribe_and_join(ui_socket, DustWeb.UIChannel, "ui:store:#{ctx.store.id}")

    assert_push "presence", %{clients: clients}
    assert Enum.any?(clients, &(&1.kind == "web" and &1.name == "presence"))
  end
end
