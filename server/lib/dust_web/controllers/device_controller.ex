defmodule DustWeb.DeviceController do
  use DustWeb, :controller

  import Ecto.Query

  alias Dust.Repo
  alias Dust.Stores.Store

  def update(conn, %{"device_id" => device_id, "name" => name}) do
    scope = conn.assigns.current_scope

    # Devices are global (client-generated ids, no org column), so renames
    # are only allowed for devices currently connected to one of this
    # org's stores — which is the only place the UI offers a rename.
    with true <- device_connected_to_org?(device_id, scope.organization),
         {:ok, device} <- Dust.Stores.rename_device(device_id, name) do
      json(conn, %{device_id: device.device_id, name: device.name})
    else
      false ->
        conn
        |> put_status(404)
        |> json(%{error: "Unknown device"})

      {:error, :not_found} ->
        conn
        |> put_status(404)
        |> json(%{error: "Unknown device"})

      {:error, _changeset} ->
        conn
        |> put_status(422)
        |> json(%{error: "Invalid name"})
    end
  end

  defp device_connected_to_org?(device_id, org) do
    case DustWeb.Presence.device_store_ids(device_id) do
      [] ->
        false

      store_ids ->
        from(s in Store, where: s.id in ^store_ids and s.organization_id == ^org.id)
        |> Repo.exists?()
    end
  end
end
