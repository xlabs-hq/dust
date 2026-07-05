defmodule DustWeb.UIChannelTest do
  use Dust.DataCase, async: false

  import Phoenix.ChannelTest

  alias Dust.Accounts
  alias Dust.Stores

  @endpoint DustWeb.Endpoint

  setup do
    {:ok, user} = Accounts.create_user(%{email: "ui-channel@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "UI", slug: "ui-channel-org"})

    {:ok, store} = Stores.create_store(org, %{name: "explorer"})

    socket = socket(DustWeb.UISocket, "test", %{user_id: user.id, organization_id: org.id})

    %{socket: socket, org: org, store: store}
  end

  test "store events forward the changed path to the client", %{socket: socket, store: store} do
    {:ok, _reply, _socket} =
      subscribe_and_join(socket, DustWeb.UIChannel, "ui:store:#{store.id}")

    broadcast = %Phoenix.Socket.Broadcast{
      topic: "store:#{store.id}",
      event: "event",
      payload: %{
        store_seq: 7,
        op: :set,
        path: "posts/hello",
        path_segments: ["posts", "hello"],
        value: %{"title" => "Hello"},
        device_id: "dev_1",
        client_op_id: "op_1"
      }
    }

    Phoenix.PubSub.broadcast(Dust.PubSub, "store:#{store.id}", broadcast)

    assert_push "changed", %{path: "posts/hello", op: :set, store_seq: 7}
  end

  test "snapshot events still ping without a path", %{socket: socket, store: store} do
    {:ok, _reply, _socket} =
      subscribe_and_join(socket, DustWeb.UIChannel, "ui:store:#{store.id}")

    broadcast = %Phoenix.Socket.Broadcast{
      topic: "store:#{store.id}",
      event: "snapshot",
      payload: %{}
    }

    Phoenix.PubSub.broadcast(Dust.PubSub, "store:#{store.id}", broadcast)

    assert_push "changed", payload
    refute Map.has_key?(payload, :path)
  end

  test "org topic pings on store changes", %{socket: socket, org: org, store: store} do
    {:ok, _reply, _socket} =
      subscribe_and_join(socket, DustWeb.UIChannel, "ui:org:#{org.slug}")

    Phoenix.PubSub.broadcast(Dust.PubSub, "org_stores:#{org.slug}", {:store_changed, store.id})

    assert_push "changed", %{}
  end

  test "joining an unknown store is rejected", %{socket: socket} do
    assert {:error, %{reason: "not_found"}} =
             subscribe_and_join(socket, DustWeb.UIChannel, "ui:store:missing/none")
  end

  test "joining another org's store is rejected", %{socket: socket} do
    {:ok, outsider} = Accounts.create_user(%{email: "outsider@example.com"})

    {:ok, other_org} =
      Accounts.create_organization_with_owner(outsider, %{name: "Other", slug: "other-ui-org"})

    {:ok, other_store} = Stores.create_store(other_org, %{name: "private"})

    assert {:error, %{reason: "not_found"}} =
             subscribe_and_join(socket, DustWeb.UIChannel, "ui:store:#{other_store.id}")

    assert {:error, %{reason: "not_found"}} =
             subscribe_and_join(
               socket,
               DustWeb.UIChannel,
               "ui:store:other-ui-org/private"
             )
  end

  test "joining another org's topic is rejected", %{socket: socket} do
    {:ok, outsider} = Accounts.create_user(%{email: "outsider2@example.com"})

    {:ok, _other_org} =
      Accounts.create_organization_with_owner(outsider, %{name: "Other2", slug: "other-ui-org2"})

    assert {:error, %{reason: "not_found"}} =
             subscribe_and_join(socket, DustWeb.UIChannel, "ui:org:other-ui-org2")
  end
end
