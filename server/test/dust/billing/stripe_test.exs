defmodule Dust.Billing.StripeTest do
  use Dust.DataCase, async: true

  import Dust.AccountsFixtures

  alias Dust.Accounts
  alias Dust.Billing.Subscription

  @customer_id "cus_test_123"

  defp org_with_customer(_context) do
    org = organization_fixture()
    {:ok, org} = Accounts.link_stripe_customer(org, @customer_id)
    %{org: org}
  end

  defp stripe_subscription(attrs) do
    price = %Stripe.Price{
      id: Map.get(attrs, :price_id, "price_pro_monthly_test"),
      recurring: %{interval: Map.get(attrs, :interval, "month")}
    }

    item = %Stripe.SubscriptionItem{
      price: price,
      current_period_end: Map.get(attrs, :current_period_end, 1_790_000_000)
    }

    %Stripe.Subscription{
      id: Map.get(attrs, :id, "sub_test_123"),
      customer: Map.get(attrs, :customer, @customer_id),
      status: Map.get(attrs, :status, "active"),
      cancel_at_period_end: Map.get(attrs, :cancel_at_period_end, false),
      items: %Stripe.List{data: [item]}
    }
  end

  describe "sync_subscription/1" do
    setup :org_with_customer

    test "activates the plan for an active subscription", %{org: org} do
      assert {:ok, _} = Dust.Billing.Stripe.sync_subscription(stripe_subscription(%{}))

      org = Accounts.get_organization!(org.id)
      assert org.plan == "pro"

      subscription = Repo.get_by!(Subscription, organization_id: org.id)
      assert subscription.stripe_subscription_id == "sub_test_123"
      assert subscription.status == "active"
      assert subscription.plan == "pro"
      assert subscription.interval == "month"
      assert subscription.current_period_end == ~U[2026-09-21 14:13:20.000000Z]
      refute subscription.cancel_at_period_end
    end

    test "upgrades pro to team on a price change", %{org: org} do
      assert {:ok, _} = Dust.Billing.Stripe.sync_subscription(stripe_subscription(%{}))

      assert {:ok, _} =
               Dust.Billing.Stripe.sync_subscription(
                 stripe_subscription(%{price_id: "price_team_yearly_test", interval: "year"})
               )

      org = Accounts.get_organization!(org.id)
      assert org.plan == "team"

      subscription = Repo.get_by!(Subscription, organization_id: org.id)
      assert subscription.plan == "team"
      assert subscription.interval == "year"
    end

    test "past_due keeps the paid plan", %{org: org} do
      assert {:ok, _} = Dust.Billing.Stripe.sync_subscription(stripe_subscription(%{}))

      assert {:ok, _} =
               Dust.Billing.Stripe.sync_subscription(stripe_subscription(%{status: "past_due"}))

      org = Accounts.get_organization!(org.id)
      assert org.plan == "pro"
    end

    test "canceled drops to free", %{org: org} do
      assert {:ok, _} = Dust.Billing.Stripe.sync_subscription(stripe_subscription(%{}))

      assert {:ok, _} =
               Dust.Billing.Stripe.sync_subscription(stripe_subscription(%{status: "canceled"}))

      org = Accounts.get_organization!(org.id)
      assert org.plan == "free"

      subscription = Repo.get_by!(Subscription, organization_id: org.id)
      assert subscription.status == "canceled"
    end

    test "an entitled subscription with an unknown price leaves the plan untouched", %{org: org} do
      assert {:ok, _} = Dust.Billing.Stripe.sync_subscription(stripe_subscription(%{}))

      assert {:ok, _} =
               Dust.Billing.Stripe.sync_subscription(
                 stripe_subscription(%{price_id: "price_not_in_config"})
               )

      org = Accounts.get_organization!(org.id)
      assert org.plan == "pro"

      subscription = Repo.get_by!(Subscription, organization_id: org.id)
      assert subscription.plan == nil
    end

    test "cancel_at_period_end is mirrored", %{org: org} do
      assert {:ok, _} =
               Dust.Billing.Stripe.sync_subscription(
                 stripe_subscription(%{cancel_at_period_end: true})
               )

      subscription = Repo.get_by!(Subscription, organization_id: org.id)
      assert subscription.cancel_at_period_end
      assert Accounts.get_organization!(org.id).plan == "pro"
    end

    test "returns an error when no org matches the customer" do
      assert {:error, :organization_not_found} =
               Dust.Billing.Stripe.sync_subscription(
                 stripe_subscription(%{customer: "cus_unknown"})
               )
    end
  end

  describe "record_event/3" do
    test "records new events and detects duplicates" do
      payload = %{"data" => %{"object" => %{"id" => "sub_1"}}}

      assert {:ok, :new, event} =
               Dust.Billing.Stripe.record_event("evt_1", "customer.subscription.updated", payload)

      assert event.stripe_event_id == "evt_1"

      assert {:ok, :duplicate} =
               Dust.Billing.Stripe.record_event("evt_1", "customer.subscription.updated", payload)
    end
  end
end
