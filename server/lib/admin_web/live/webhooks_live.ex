defmodule AdminWeb.WebhooksLive do
  use AdminWeb, :live_view

  import Ecto.Query

  alias Dust.Repo
  alias Dust.Webhooks
  alias Dust.Webhooks.Webhook

  @shown 200

  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "Webhooks", rows: load_rows())}
  end

  def handle_event("reactivate", %{"id" => id}, socket) do
    Webhooks.reactivate(id)
    {:noreply, assign(socket, rows: load_rows())}
  end

  defp load_rows do
    Webhook
    |> order_by([w], desc: w.updated_at)
    |> limit(@shown)
    |> preload(store: :organization)
    |> Repo.all()
    |> Enum.map(fn webhook ->
      last_error =
        if webhook.failure_count > 0 or not webhook.active do
          webhook.id
          |> Webhooks.list_deliveries(limit: 5)
          |> Enum.find_value(& &1.error)
        end

      %{webhook: webhook, last_error: last_error, failing?: failing?(webhook)}
    end)
    |> Enum.sort_by(fn row -> {!row.failing?, row.webhook.store.organization.slug} end)
  end

  defp failing?(webhook), do: webhook.failure_count > 0 or not webhook.active

  def render(assigns) do
    ~H"""
    <h1 class="text-2xl font-bold text-gray-900 mb-1">Webhooks</h1>
    <p class="text-sm text-gray-500 mb-6">
      Every registered endpoint across all organizations — failing endpoints first.
    </p>

    <div class="bg-white shadow rounded-lg overflow-hidden">
      <table class="min-w-full divide-y divide-gray-200">
        <thead class="bg-gray-50">
          <tr>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Store</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">URL</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Status</th>
            <th class="px-4 py-3 text-right text-xs font-medium text-gray-500 uppercase">
              Failures
            </th>
            <th class="px-4 py-3 text-right text-xs font-medium text-gray-500 uppercase">
              Delivered seq
            </th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">
              Last error
            </th>
            <th class="px-4 py-3"></th>
          </tr>
        </thead>
        <tbody class="divide-y divide-gray-200">
          <tr :for={row <- @rows} class="hover:bg-gray-50">
            <td class="px-4 py-3 text-sm whitespace-nowrap">
              <a
                href={~p"/stores/#{row.webhook.store.id}"}
                class="text-blue-600 hover:text-blue-800 font-medium"
              >
                {row.webhook.store.organization.slug}/{row.webhook.store.name}
              </a>
            </td>
            <td class="px-4 py-3 text-xs font-mono text-gray-600 max-w-xs truncate">
              {row.webhook.url}
            </td>
            <td class="px-4 py-3 text-sm">
              <span class={[
                "inline-flex items-center px-2 py-0.5 rounded text-xs font-medium",
                if(row.webhook.active,
                  do: "bg-green-100 text-green-800",
                  else: "bg-red-100 text-red-800"
                )
              ]}>
                {if row.webhook.active, do: "active", else: "disabled"}
              </span>
            </td>
            <td class={[
              "px-4 py-3 text-sm text-right tabular-nums",
              if(row.webhook.failure_count > 0, do: "text-red-600 font-medium", else: "text-gray-500")
            ]}>
              {row.webhook.failure_count}
            </td>
            <td class="px-4 py-3 text-sm text-right tabular-nums text-gray-500">
              {row.webhook.last_delivered_seq}
            </td>
            <td class="px-4 py-3 text-xs text-gray-500 max-w-xs truncate" title={row.last_error}>
              {row.last_error || "--"}
            </td>
            <td class="px-4 py-3 text-right">
              <button
                :if={row.failing?}
                type="button"
                phx-click="reactivate"
                phx-value-id={row.webhook.id}
                class="px-2.5 py-1 rounded text-xs font-medium bg-white border border-gray-300 text-gray-700 hover:bg-gray-50"
              >
                Re-enable
              </button>
            </td>
          </tr>
        </tbody>
      </table>
      <div :if={@rows == []} class="p-8 text-center text-gray-500">
        No webhooks registered yet.
      </div>
    </div>
    """
  end
end
