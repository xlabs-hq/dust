defmodule DustWeb.UIChannel do
  @moduledoc """
  Read-only channel for the browser UI.

  Subscribes to PubSub topics and forwards change notifications to the client.
  The client uses these to trigger Inertia partial reloads.
  """
  use Phoenix.Channel

  alias Dust.Stores

  # Joins are org-gated: the socket token carries the organization the
  # user was browsing, and both topics reveal live activity (changed
  # paths, presence identities), so a store or org outside that
  # organization is treated as not found.
  @impl true
  def join("ui:store:" <> store_ref, _params, socket) do
    with {:ok, store} <- resolve_store(store_ref),
         true <- store.organization_id == socket.assigns.organization_id do
      # Subscribe to the same PubSub topic the StoreChannel broadcasts on
      Phoenix.PubSub.subscribe(Dust.PubSub, "store:#{store_ref}")
      Phoenix.PubSub.subscribe(Dust.PubSub, DustWeb.Presence.store_topic(store.id))
      send(self(), :presence_init)

      {:ok, assign(socket, :store_id, store.id)}
    else
      _ -> {:error, %{reason: "not_found"}}
    end
  end

  def join("ui:org:" <> org_slug, _params, socket) do
    case Dust.Repo.get_by(Dust.Accounts.Organization, slug: org_slug) do
      %{id: id} ->
        if id == socket.assigns.organization_id do
          Phoenix.PubSub.subscribe(Dust.PubSub, "org_stores:#{org_slug}")
          {:ok, socket}
        else
          {:error, %{reason: "not_found"}}
        end

      nil ->
        {:error, %{reason: "not_found"}}
    end
  end

  # Forward store channel broadcasts to the UI client. Ops carry the
  # changed path so the explorer can patch and pulse the affected key
  # instead of reloading; consumers that ignore the payload keep working.
  @impl true
  def handle_info(%Phoenix.Socket.Broadcast{event: "event", payload: payload}, socket) do
    push(socket, "changed", %{
      path: Map.get(payload, :path),
      op: Map.get(payload, :op),
      store_seq: Map.get(payload, :store_seq)
    })

    {:noreply, socket}
  end

  def handle_info(%Phoenix.Socket.Broadcast{event: "snapshot"}, socket) do
    push(socket, "changed", %{})
    {:noreply, socket}
  end

  # Org-level store change notifications
  def handle_info({:store_changed, _store_id}, socket) do
    push(socket, "changed", %{})
    {:noreply, socket}
  end

  # Track the browser tab as a viewer, then send the initial client list.
  def handle_info(:presence_init, socket) do
    :ok =
      DustWeb.Presence.track_viewer(
        self(),
        socket.assigns.store_id,
        socket.assigns.user_id,
        viewer_label(socket)
      )

    push_presence(socket)
    {:noreply, socket}
  end

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    if socket.assigns[:store_id], do: push_presence(socket)
    {:noreply, socket}
  end

  def handle_info(_msg, socket) do
    {:noreply, socket}
  end

  defp push_presence(socket) do
    push(socket, "presence", %{
      clients: DustWeb.Presence.store_clients(socket.assigns.store_id)
    })
  end

  defp viewer_label(socket) do
    case Dust.Repo.get(Dust.Accounts.User, socket.assigns.user_id) do
      %{email: email} -> email |> String.split("@") |> hd()
      _ -> "viewer"
    end
  end

  defp resolve_store(store_ref) do
    if String.contains?(store_ref, "/") do
      case Stores.get_store_by_full_name(store_ref) do
        nil -> {:error, :not_found}
        store -> {:ok, store}
      end
    else
      case Dust.Repo.get(Stores.Store, store_ref) do
        nil -> {:error, :not_found}
        store -> {:ok, store}
      end
    end
  end
end
