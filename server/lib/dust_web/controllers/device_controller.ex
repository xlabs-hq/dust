defmodule DustWeb.DeviceController do
  use DustWeb, :controller

  def update(conn, %{"device_id" => device_id, "name" => name}) do
    case Dust.Stores.rename_device(device_id, name) do
      {:ok, device} ->
        json(conn, %{device_id: device.device_id, name: device.name})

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
end
