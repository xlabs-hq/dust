defmodule DustWeb.DashboardController do
  use DustWeb, :controller

  import Ecto.Query

  alias Dust.Billing.Limits
  alias Dust.Repo
  alias Dust.Stores.Store
  alias Dust.Sync

  @activity_store_cap 12
  @activity_ops_per_store 5
  @activity_size 12

  def index(conn, _params) do
    scope = conn.assigns.current_scope
    org = scope.organization

    conn
    |> assign(:page_title, "Dashboard")
    |> render_inertia("Dashboard/Index", %{
      stats: Dust.Stores.get_org_stats(org),
      usage: usage(org),
      activity: recent_activity(org),
      webhooks: Dust.Webhooks.org_health(org)
    })
  end

  defp usage(org) do
    limits = Limits.for_plan(org.plan)
    summary = Dust.Stores.usage_summary(org)

    %{
      plan: org.plan,
      retention_days: limits.retention_days,
      stores: %{used: summary.stores, limit: serialize_limit(limits.stores)},
      keys: %{
        store: summary.largest_store && summary.largest_store.name,
        used: (summary.largest_store && summary.largest_store.entry_count) || 0,
        limit: limits.keys_per_store
      },
      storage: %{used: summary.storage_bytes, limit: limits.file_storage_bytes}
    }
  end

  defp serialize_limit(:unlimited), do: nil
  defp serialize_limit(limit), do: limit

  # Ops live in per-store SQLite files, so a cross-store feed merges the
  # most recent ops from each store. Capped per store and overall — this
  # is a glanceable feed, not the audit log.
  defp recent_activity(org) do
    from(s in Store,
      where: s.organization_id == ^org.id and s.status == :active,
      order_by: [desc: s.updated_at],
      limit: @activity_store_cap
    )
    |> Repo.all()
    |> Enum.flat_map(fn store ->
      store.id
      |> Sync.get_ops_page(limit: @activity_ops_per_store)
      |> Enum.map(fn op ->
        %{
          store: store.name,
          seq: op.store_seq,
          op: op.op,
          path: op.path,
          at: op.inserted_at
        }
      end)
    end)
    |> Enum.sort_by(& &1.at, :desc)
    |> Enum.take(@activity_size)
  end
end
