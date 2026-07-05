defmodule Dust.Admin.OverviewTest do
  use Dust.DataCase, async: true

  import Dust.AccountsFixtures

  alias Dust.Admin.Overview
  alias Dust.Billing.Subscription
  alias Dust.Stores.Store
  alias Dust.Webhooks.Webhook

  test "snapshot counts organizations and users" do
    org = organization_fixture(%{slug: "overview-org"})

    stats = Overview.snapshot()

    assert stats.org_count >= 1
    assert stats.user_count >= 1
    assert stats.orgs_this_week >= 1
    assert Enum.any?(stats.recent_orgs, &(&1.id == org.id))
  end

  test "recent orgs carry member counts" do
    org = organization_fixture(%{slug: "member-count-org"})

    stats = Overview.snapshot()

    recent = Enum.find(stats.recent_orgs, &(&1.id == org.id))
    assert recent.member_count == 1
  end

  test "mrr sums entitled subscriptions by plan and interval" do
    org_a = organization_fixture()
    org_b = organization_fixture()
    org_c = organization_fixture()

    insert_subscription(org_a, plan: "pro", interval: "month", status: "active")
    insert_subscription(org_b, plan: "team", interval: "year", status: "past_due")
    # Canceled subscriptions contribute nothing.
    insert_subscription(org_c, plan: "team", interval: "month", status: "canceled")

    stats = Overview.snapshot()

    assert stats.mrr_cents == 1_200 + 4_083
    assert stats.paid_subscription_count == 2
  end

  test "failing webhooks counts endpoints with failures or disabled" do
    org = organization_fixture()
    store = Repo.insert!(%Store{name: "wh-store", organization_id: org.id})

    Repo.insert!(%Webhook{url: "https://ok.example", secret: "whsec_a", store_id: store.id})

    Repo.insert!(%Webhook{
      url: "https://flaky.example",
      secret: "whsec_b",
      store_id: store.id,
      failure_count: 3
    })

    Repo.insert!(%Webhook{
      url: "https://dead.example",
      secret: "whsec_c",
      store_id: store.id,
      active: false
    })

    stats = Overview.snapshot()

    assert stats.failing_webhook_count == 2
  end

  defp insert_subscription(org, attrs) do
    Repo.insert!(%Subscription{
      organization_id: org.id,
      stripe_subscription_id: "sub_#{System.unique_integer([:positive])}",
      status: Keyword.fetch!(attrs, :status),
      plan: Keyword.fetch!(attrs, :plan),
      interval: Keyword.fetch!(attrs, :interval),
      price_id: "price_test"
    })
  end
end
