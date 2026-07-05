defmodule Dust.Admin.Overview do
  @moduledoc """
  Aggregate stats for the admin overview page: business rollups (orgs,
  plans, MRR) and system health (stores, ops, webhooks, Oban queues).

  Read-only; every number comes from Postgres. MRR is a display-only
  estimate derived from the plan/interval of entitled subscriptions —
  Stripe remains the source of truth for actual revenue.
  """

  import Ecto.Query

  alias Dust.Accounts.Organization
  alias Dust.Accounts.OrganizationMembership
  alias Dust.Accounts.User
  alias Dust.Billing.Subscription
  alias Dust.Repo
  alias Dust.Stores.Store
  alias Dust.Webhooks.Webhook

  # Monthly revenue in cents per {plan, interval}. Yearly plans are two
  # months free, so their monthly equivalent is amount / 12.
  @monthly_cents %{
    {"pro", "month"} => 1_200,
    {"pro", "year"} => 1_000,
    {"team", "month"} => 4_900,
    {"team", "year"} => 4_083
  }

  def snapshot do
    %{
      org_count: Repo.aggregate(Organization, :count),
      orgs_this_week: orgs_this_week(),
      user_count: Repo.aggregate(User, :count),
      store_count: Repo.aggregate(Store, :count),
      entry_count: Repo.aggregate(Store, :sum, :entry_count) || 0,
      op_count: Repo.aggregate(Store, :sum, :op_count) || 0,
      plan_breakdown: plan_breakdown(),
      mrr_cents: mrr_cents(),
      paid_subscription_count: paid_subscription_count(),
      failing_webhook_count: failing_webhook_count(),
      integrity_alert_count: Dust.Stores.count_integrity_alerts(),
      oban_states: oban_states(),
      recent_orgs: recent_orgs()
    }
  end

  defp orgs_this_week do
    week_ago = DateTime.add(DateTime.utc_now(), -7, :day)

    Organization
    |> where([o], o.inserted_at >= ^week_ago)
    |> Repo.aggregate(:count)
  end

  defp plan_breakdown do
    Organization
    |> group_by([o], o.plan)
    |> select([o], {o.plan, count(o.id)})
    |> Repo.all()
    |> Map.new()
  end

  defp entitled_subscriptions_query do
    where(Subscription, [s], s.status in ^Subscription.entitled_statuses())
  end

  defp paid_subscription_count do
    Repo.aggregate(entitled_subscriptions_query(), :count)
  end

  defp mrr_cents do
    entitled_subscriptions_query()
    |> group_by([s], [s.plan, s.interval])
    |> select([s], {s.plan, s.interval, count(s.id)})
    |> Repo.all()
    |> Enum.reduce(0, fn {plan, interval, count}, acc ->
      acc + Map.get(@monthly_cents, {plan, interval}, 0) * count
    end)
  end

  defp failing_webhook_count do
    Webhook
    |> where([w], w.failure_count > 0 or w.active == false)
    |> Repo.aggregate(:count)
  end

  defp oban_states do
    Oban.Job
    |> group_by([j], j.state)
    |> select([j], {j.state, count(j.id)})
    |> Repo.all()
    |> Map.new()
  end

  defp recent_orgs do
    member_counts =
      OrganizationMembership
      |> where([m], is_nil(m.deleted_at))
      |> group_by([m], m.organization_id)
      |> select([m], %{organization_id: m.organization_id, count: count(m.id)})

    Organization
    |> join(:left, [o], mc in subquery(member_counts), on: mc.organization_id == o.id)
    |> order_by([o], desc: o.inserted_at)
    |> limit(5)
    |> select([o, mc], %{
      id: o.id,
      slug: o.slug,
      name: o.name,
      plan: o.plan,
      member_count: coalesce(mc.count, 0),
      inserted_at: o.inserted_at
    })
    |> Repo.all()
  end
end
