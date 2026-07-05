defmodule AdminWeb.BillingLive do
  use AdminWeb, :live_view

  import Ecto.Query

  alias Dust.Billing.StripeEvent
  alias Dust.Billing.Subscription
  alias Dust.Repo

  @events_shown 50

  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "Billing",
       subscriptions: load_subscriptions(),
       events: load_events()
     )}
  end

  defp load_subscriptions do
    Subscription
    |> order_by([s], desc: s.updated_at)
    |> preload(:organization)
    |> Repo.all()
    |> Enum.map(fn sub ->
      effective_plan =
        if sub.status in Subscription.entitled_statuses(), do: sub.plan, else: "free"

      %{
        sub: sub,
        effective_plan: effective_plan,
        drift?: effective_plan != nil and sub.organization.plan != effective_plan
      }
    end)
  end

  defp load_events do
    StripeEvent
    |> order_by([e], desc: e.inserted_at)
    |> limit(@events_shown)
    |> Repo.all()
  end

  def render(assigns) do
    ~H"""
    <h1 class="text-2xl font-bold text-gray-900 mb-6">Billing</h1>

    <div class="bg-white shadow rounded-lg overflow-hidden mb-8">
      <h2 class="text-sm font-semibold text-gray-900 px-5 pt-5 pb-3">Subscriptions</h2>
      <table class="min-w-full divide-y divide-gray-200">
        <thead class="bg-gray-50">
          <tr>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Org</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Plan</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Status</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">
              Period end
            </th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Drift</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-gray-200">
          <tr :for={row <- @subscriptions} class="hover:bg-gray-50">
            <td class="px-4 py-3 text-sm">
              <a
                href={~p"/orgs/#{row.sub.organization.id}"}
                class="text-blue-600 hover:text-blue-800 font-medium"
              >
                {row.sub.organization.slug}
              </a>
            </td>
            <td class="px-4 py-3 text-sm text-gray-700">
              {row.sub.plan}/{row.sub.interval}
            </td>
            <td class="px-4 py-3 text-sm">
              <span class={[
                "inline-flex items-center px-2 py-0.5 rounded text-xs font-medium",
                status_badge_class(row.sub.status)
              ]}>
                {row.sub.status}
              </span>
              <span :if={row.sub.cancel_at_period_end} class="ml-2 text-xs text-amber-700">
                cancels at period end
              </span>
            </td>
            <td class="px-4 py-3 text-sm text-gray-500">
              {row.sub.current_period_end &&
                Calendar.strftime(row.sub.current_period_end, "%Y-%m-%d")}
            </td>
            <td class="px-4 py-3 text-sm">
              <span
                :if={row.drift?}
                class="inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-red-100 text-red-800"
                title={"org.plan=#{row.sub.organization.plan} but subscription implies #{row.effective_plan}"}
              >
                org: {row.sub.organization.plan} ≠ {row.effective_plan}
              </span>
              <span :if={!row.drift?} class="text-gray-400 text-xs">in sync</span>
            </td>
          </tr>
        </tbody>
      </table>
      <div :if={@subscriptions == []} class="p-8 text-center text-gray-500">
        No subscriptions yet.
      </div>
    </div>

    <div class="bg-white shadow rounded-lg overflow-hidden">
      <h2 class="text-sm font-semibold text-gray-900 px-5 pt-5 pb-3">
        Stripe events <span class="font-normal text-gray-400">(latest {length(@events)})</span>
      </h2>
      <table class="min-w-full divide-y divide-gray-200">
        <thead class="bg-gray-50">
          <tr>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Event</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Type</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">Received</th>
            <th class="px-4 py-3 text-left text-xs font-medium text-gray-500 uppercase">
              Processed
            </th>
          </tr>
        </thead>
        <tbody class="divide-y divide-gray-200">
          <tr :for={event <- @events} class="hover:bg-gray-50">
            <td class="px-4 py-3 text-xs font-mono text-gray-500">{event.stripe_event_id}</td>
            <td class="px-4 py-3 text-sm text-gray-700">{event.type}</td>
            <td class="px-4 py-3 text-sm text-gray-500">
              {Calendar.strftime(event.inserted_at, "%Y-%m-%d %H:%M")}
            </td>
            <td class="px-4 py-3 text-sm">
              <span :if={event.processed_at} class="text-gray-500">
                {Calendar.strftime(event.processed_at, "%Y-%m-%d %H:%M")}
              </span>
              <span
                :if={!event.processed_at}
                class="inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-red-100 text-red-800"
              >
                unprocessed
              </span>
            </td>
          </tr>
        </tbody>
      </table>
      <div :if={@events == []} class="p-8 text-center text-gray-500">
        No Stripe events received yet.
      </div>
    </div>
    """
  end

  defp status_badge_class("active"), do: "bg-green-100 text-green-800"
  defp status_badge_class("trialing"), do: "bg-blue-100 text-blue-800"
  defp status_badge_class("past_due"), do: "bg-amber-100 text-amber-800"
  defp status_badge_class(_), do: "bg-gray-100 text-gray-800"
end
