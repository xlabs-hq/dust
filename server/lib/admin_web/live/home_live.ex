defmodule AdminWeb.HomeLive do
  use AdminWeb, :live_view

  alias Dust.Admin.Overview

  @refresh_ms 30_000

  def mount(_params, _session, socket) do
    if connected?(socket) do
      Process.send_after(self(), :refresh, @refresh_ms)
    end

    {:ok,
     assign(socket,
       page_title: "Overview",
       stats: Overview.snapshot(),
       connected_now: DustWeb.Presence.connected_count()
     )}
  end

  def handle_info(:refresh, socket) do
    Process.send_after(self(), :refresh, @refresh_ms)

    {:noreply,
     assign(socket,
       stats: Overview.snapshot(),
       connected_now: DustWeb.Presence.connected_count()
     )}
  end

  def render(assigns) do
    ~H"""
    <h1 class="text-2xl font-bold text-gray-900 mb-6">Overview</h1>

    <div class="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
      <.kpi label="Organizations" value={@stats.org_count}>
        <:sub>{@stats.orgs_this_week} new this week</:sub>
      </.kpi>
      <.kpi label="MRR" value={format_mrr(@stats.mrr_cents)}>
        <:sub>{@stats.paid_subscription_count} paid subscriptions</:sub>
      </.kpi>
      <.kpi label="Users" value={@stats.user_count} />
      <.kpi label="Stores" value={@stats.store_count}>
        <:sub>{format_count(@stats.entry_count)} entries · {format_count(@stats.op_count)} ops</:sub>
      </.kpi>
    </div>

    <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
      <div class="bg-white shadow rounded-lg p-5">
        <h2 class="text-sm font-semibold text-gray-900 mb-3">Plans</h2>
        <dl class="space-y-2">
          <div
            :for={plan <- ["free", "pro", "team"]}
            class="flex items-center justify-between text-sm"
          >
            <dt class="text-gray-600 capitalize">{plan}</dt>
            <dd class="font-medium text-gray-900">{Map.get(@stats.plan_breakdown, plan, 0)}</dd>
          </div>
        </dl>
      </div>

      <div class="bg-white shadow rounded-lg p-5">
        <h2 class="text-sm font-semibold text-gray-900 mb-3">
          <a href="/oban" class="hover:text-blue-600">Jobs →</a>
        </h2>
        <dl class="space-y-2">
          <div
            :for={{state, tone} <- job_states()}
            class="flex items-center justify-between text-sm"
          >
            <dt class="text-gray-600 capitalize">{state}</dt>
            <dd class={["font-medium", state_class(tone, Map.get(@stats.oban_states, state, 0))]}>
              {Map.get(@stats.oban_states, state, 0)}
            </dd>
          </div>
        </dl>
        <p
          :if={Map.get(@stats.oban_states, "discarded", 0) > 0}
          id="oban-discarded-warning"
          class="mt-3 text-xs text-red-600"
        >
          Discarded jobs need attention — see the Jobs dashboard.
        </p>
      </div>

      <div class="bg-white shadow rounded-lg p-5">
        <h2 class="text-sm font-semibold text-gray-900 mb-3">Data health</h2>
        <dl class="space-y-2">
          <div class="flex items-center justify-between text-sm">
            <dt class="text-gray-600">Clients connected now</dt>
            <dd id="connected-now" class="font-medium text-gray-900">{@connected_now}</dd>
          </div>
          <div class="flex items-center justify-between text-sm">
            <dt class="text-gray-600">Failing or disabled webhooks</dt>
            <dd class={[
              "font-medium",
              if(@stats.failing_webhook_count > 0, do: "text-red-600", else: "text-gray-900")
            ]}>
              {@stats.failing_webhook_count}
            </dd>
          </div>
          <div class="flex items-center justify-between text-sm">
            <dt class="text-gray-600">Store integrity alerts</dt>
            <dd
              id="integrity-alert-count"
              class={[
                "font-medium",
                if(@stats.integrity_alert_count > 0, do: "text-red-600", else: "text-gray-900")
              ]}
            >
              {@stats.integrity_alert_count}
            </dd>
          </div>
        </dl>
      </div>
    </div>

    <div class="bg-white shadow rounded-lg overflow-hidden mt-6">
      <h2 class="text-sm font-semibold text-gray-900 px-5 pt-5 pb-3">Recent organizations</h2>
      <table class="min-w-full divide-y divide-gray-200">
        <tbody class="divide-y divide-gray-200">
          <tr :for={org <- @stats.recent_orgs} class="hover:bg-gray-50">
            <td class="px-5 py-3 text-sm">
              <a href={~p"/orgs/#{org.id}"} class="text-blue-600 hover:text-blue-800 font-medium">
                {org.slug}
              </a>
              <span :if={org.name != org.slug} class="text-gray-400 ml-1">({org.name})</span>
            </td>
            <td class="px-5 py-3 text-sm text-gray-600 capitalize">{org.plan}</td>
            <td class="px-5 py-3 text-sm text-gray-600 text-right">
              {org.member_count} {if org.member_count == 1, do: "member", else: "members"}
            </td>
            <td class="px-5 py-3 text-sm text-gray-500 text-right">
              {Calendar.strftime(org.inserted_at, "%Y-%m-%d %H:%M")}
            </td>
          </tr>
        </tbody>
      </table>
      <div :if={@stats.recent_orgs == []} class="p-8 text-center text-gray-500">
        No organizations yet.
      </div>
    </div>
    """
  end

  attr :label, :string, required: true
  attr :value, :any, required: true
  slot :sub

  defp kpi(assigns) do
    ~H"""
    <div class="bg-white shadow rounded-lg p-5">
      <div class="text-xs font-medium text-gray-500 uppercase tracking-wider">{@label}</div>
      <div class="mt-1 text-2xl font-semibold text-gray-900">{@value}</div>
      <div :if={@sub != []} class="mt-1 text-xs text-gray-500">{render_slot(@sub)}</div>
    </div>
    """
  end

  defp job_states do
    [
      {"executing", :neutral},
      {"available", :neutral},
      {"scheduled", :neutral},
      {"retryable", :warn},
      {"discarded", :bad}
    ]
  end

  defp state_class(_tone, 0), do: "text-gray-900"
  defp state_class(:neutral, _count), do: "text-gray-900"
  defp state_class(:warn, _count), do: "text-amber-600"
  defp state_class(:bad, _count), do: "text-red-600"

  defp format_mrr(cents) do
    "$#{:erlang.float_to_binary(cents / 100, decimals: 2)}"
  end

  defp format_count(n) when n >= 1_000_000, do: "#{Float.round(n / 1_000_000, 1)}M"
  defp format_count(n) when n >= 1_000, do: "#{Float.round(n / 1_000, 1)}k"
  defp format_count(n), do: "#{n}"
end
