defmodule AdminWeb.BillingLiveTest do
  use AdminWeb.ConnCase, async: true

  import Dust.AccountsFixtures

  alias Dust.Billing.Subscription
  alias Dust.Repo

  defp insert_subscription(org, attrs) do
    Repo.insert!(%Subscription{
      organization_id: org.id,
      stripe_subscription_id: "sub_#{System.unique_integer([:positive])}",
      status: Keyword.get(attrs, :status, "active"),
      plan: Keyword.get(attrs, :plan, "pro"),
      interval: "month",
      price_id: "price_test"
    })
  end

  test "lists subscriptions and flags plan drift", %{conn: conn} do
    # In-sync: subscription says pro, org.plan is pro.
    synced = organization_fixture(%{slug: "billing-synced"})
    {:ok, synced} = Dust.Accounts.update_organization_plan(synced, "pro")
    insert_subscription(synced, plan: "pro")

    # Drifted: subscription says team, org.plan is still free.
    drifted = organization_fixture(%{slug: "billing-drifted"})
    insert_subscription(drifted, plan: "team")

    {:ok, _view, html} = live(conn, ~p"/billing")

    assert html =~ "billing-synced"
    assert html =~ "billing-drifted"
    assert html =~ "org: free ≠ team"
    refute html =~ "org: pro ≠ pro"
  end

  test "highlights unprocessed stripe events", %{conn: conn} do
    {:ok, :new, _} =
      Dust.Billing.Stripe.record_event("evt_admin_test", "customer.subscription.updated", %{})

    {:ok, _view, html} = live(conn, ~p"/billing")

    assert html =~ "evt_admin_test"
    assert html =~ "unprocessed"
  end
end
