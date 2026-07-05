defmodule DustWeb.StoreController do
  use DustWeb, :controller

  def index(conn, _params) do
    scope = conn.assigns.current_scope
    stores = Dust.Stores.list_stores(scope.organization)

    conn
    |> assign(:page_title, "Stores")
    |> render_inertia("Stores/Index", %{
      stores: serialize_stores(stores, scope.organization)
    })
  end

  def show(conn, %{"name" => store_name}) do
    scope = conn.assigns.current_scope
    store = Dust.Stores.get_store_by_org_and_name!(scope.organization, store_name)
    ops = Dust.Sync.get_ops_page(store.id, limit: 50)
    current_seq = Dust.Sync.current_seq(store.id)

    conn
    |> assign(:page_title, store.name)
    |> render_inertia("Stores/Show", %{
      store: serialize_store(store, scope.organization),
      ops: serialize_ops(ops),
      current_seq: current_seq,
      earliest_seq: time_travel_floor(store.id)
    })
  end

  def new(conn, _params) do
    conn
    |> assign(:page_title, "Create Store")
    |> render_inertia("Stores/Create", %{})
  end

  def create(conn, %{"name" => name}) do
    scope = conn.assigns.current_scope

    case Dust.Stores.create_store(scope.organization, %{name: name}) do
      {:ok, store} ->
        conn
        |> put_flash(:info, "Store created")
        |> redirect(to: ~p"/#{scope.organization.slug}/stores/#{store.name}")

      {:error, :limit_exceeded, %{limit: limit}} ->
        conn
        |> put_flash(
          :error,
          "Store limit reached (maximum #{limit}). Delete an existing store or upgrade your plan."
        )
        |> redirect(to: ~p"/#{scope.organization.slug}/stores")

      {:error, changeset} ->
        conn
        |> assign(:page_title, "Create Store")
        |> render_inertia("Stores/Create", %{errors: format_errors(changeset)})
    end
  end

  # Serialization

  defp serialize_stores(stores, organization) do
    Enum.map(stores, fn store -> serialize_store(store, organization) end)
  end

  defp serialize_store(store, organization) do
    %{
      id: store.id,
      name: store.name,
      full_name: "#{organization.slug}/#{store.name}",
      status: store.status,
      inserted_at: store.inserted_at,
      expires_at: store.expires_at,
      entry_count: Dust.Sync.entry_count(store.id)
    }
  end

  def delete(conn, %{"name" => store_name}) do
    scope = conn.assigns.current_scope
    store = Dust.Stores.get_store_by_org_and_name!(scope.organization, store_name)

    case Dust.Stores.delete_store(store, scope.organization) do
      :ok ->
        conn
        |> put_flash(:info, "Store #{store.name} deleted")
        |> redirect(to: "/#{scope.organization.slug}/stores")

      {:error, _} ->
        conn
        |> put_flash(:error, "Could not delete the store.")
        |> redirect(to: "/#{scope.organization.slug}/stores/#{store.name}")
    end
  end

  # The oldest seq rollback/diff can reach: the latest snapshot if one
  # exists (compaction pruned older ops), otherwise the earliest op.
  defp time_travel_floor(store_id) do
    case Dust.Sync.get_latest_snapshot(store_id) do
      %{snapshot_seq: seq} -> seq
      _ -> Dust.Sync.earliest_op_seq(store_id) || 0
    end
  end

  defp serialize_ops(ops) do
    Enum.map(ops, fn op ->
      %{
        store_seq: op.store_seq,
        op: op.op,
        path: op.path,
        value: op.value,
        device_id: op.device_id,
        inserted_at: op.inserted_at
      }
    end)
  end

  defp format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
