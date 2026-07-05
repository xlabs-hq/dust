defmodule DustWeb.Presence do
  @moduledoc """
  Presence tracking for connected clients.

  Every store connection is tracked on two topics: the canonical
  per-store topic `presence:store:<store_id>` (drives the store page's
  presence strip) and the global `presence:all` topic (drives the admin
  "connected now" figure). Web viewers on the store page are tracked on
  the per-store topic only — they are readers, not sync clients.
  """
  use Phoenix.Presence, otp_app: :dust, pubsub_server: Dust.PubSub

  @global_topic "presence:all"

  def store_topic(store_id), do: "presence:store:#{store_id}"

  def global_topic, do: @global_topic

  def track_device(pid, store_id, device_id) do
    meta = %{kind: "device", device_id: device_id, connected_at: System.system_time(:second)}
    {:ok, _} = track(pid, store_topic(store_id), device_id, meta)
    {:ok, _} = track(pid, @global_topic, device_id, Map.put(meta, :store_id, store_id))
    :ok
  end

  def track_viewer(pid, store_id, user_id, label) do
    meta = %{
      kind: "web",
      label: label,
      connected_at: System.system_time(:second)
    }

    {:ok, _} = track(pid, store_topic(store_id), "web:#{user_id}", meta)
    :ok
  end

  @doc """
  The store's connected clients, device names resolved, ready for the UI.
  """
  def store_clients(store_id) do
    presences = list(store_topic(store_id))

    device_ids =
      for {_key, %{metas: metas}} <- presences,
          %{kind: "device", device_id: device_id} <- metas,
          uniq: true,
          do: device_id

    names = Dust.Stores.device_names(device_ids)

    presences
    |> Enum.flat_map(fn {key, %{metas: metas}} ->
      # One entry per key; first meta wins (a device reconnecting briefly
      # has two metas for the same connection identity).
      case metas do
        [meta | _] -> [serialize_client(key, meta, names)]
        [] -> []
      end
    end)
    |> Enum.sort_by(&{&1.kind, &1.name || &1.key}, :asc)
  end

  @doc "Unique clients connected across all stores right now."
  def connected_count do
    @global_topic |> list() |> map_size()
  end

  @doc "Store ids a device is currently connected to."
  def device_store_ids(device_id) do
    case list(@global_topic) do
      %{^device_id => %{metas: metas}} ->
        metas |> Enum.map(&Map.get(&1, :store_id)) |> Enum.reject(&is_nil/1) |> Enum.uniq()

      _ ->
        []
    end
  end

  defp serialize_client(key, %{kind: "device"} = meta, names) do
    %{
      key: key,
      kind: "device",
      device_id: meta.device_id,
      name: Map.get(names, meta.device_id),
      connected_at: meta.connected_at
    }
  end

  defp serialize_client(key, meta, _names) do
    %{
      key: key,
      kind: Map.get(meta, :kind, "web"),
      device_id: nil,
      name: Map.get(meta, :label),
      connected_at: meta.connected_at
    }
  end
end
