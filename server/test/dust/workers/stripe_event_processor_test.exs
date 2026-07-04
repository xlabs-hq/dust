defmodule Dust.Workers.StripeEventProcessorTest do
  # async: false — points :stripity_stripe at a per-test Bypass server via
  # global application env.
  use Dust.DataCase, async: false
  use Oban.Testing, repo: Dust.Repo

  import Dust.AccountsFixtures

  alias Dust.Accounts
  alias Dust.Billing.StripeEvent
  alias Dust.Billing.Subscription
  alias Dust.Workers.StripeEventProcessor

  @customer_id "cus_worker_test"
  @subscription_id "sub_worker_test"

  setup do
    bypass = Bypass.open()
    original = Application.get_env(:stripity_stripe, :api_base_url)
    Application.put_env(:stripity_stripe, :api_base_url, "http://localhost:#{bypass.port}")

    on_exit(fn ->
      case original do
        nil -> Application.delete_env(:stripity_stripe, :api_base_url)
        value -> Application.put_env(:stripity_stripe, :api_base_url, value)
      end
    end)

    org = organization_fixture()
    {:ok, org} = Accounts.link_stripe_customer(org, @customer_id)

    %{bypass: bypass, org: org}
  end

  defp stub_subscription(bypass, attrs) do
    body =
      Jason.encode!(%{
        "id" => @subscription_id,
        "object" => "subscription",
        "customer" => Map.get(attrs, :customer, @customer_id),
        "status" => Map.get(attrs, :status, "active"),
        "cancel_at_period_end" => false,
        "items" => %{
          "object" => "list",
          "has_more" => false,
          "url" => "/v1/subscription_items",
          "data" => [
            %{
              "object" => "subscription_item",
              "id" => "si_1",
              "current_period_end" => 1_790_000_000,
              "price" => %{
                "object" => "price",
                "id" => Map.get(attrs, :price_id, "price_team_monthly_test"),
                "recurring" => %{"interval" => "month"}
              }
            }
          ]
        }
      })

    Bypass.expect(bypass, "GET", "/v1/subscriptions/#{@subscription_id}", fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.resp(200, body)
    end)
  end

  defp insert_event(type, object) do
    {:ok, :new, event} =
      Dust.Billing.Stripe.record_event("evt_#{System.unique_integer([:positive])}", type, %{
        "data" => %{"object" => object}
      })

    event
  end

  test "processes a subscription event end to end", %{bypass: bypass, org: org} do
    stub_subscription(bypass, %{})
    event = insert_event("customer.subscription.updated", %{"id" => @subscription_id})

    assert {:ok, _} =
             perform_job(StripeEventProcessor, %{"stripe_event_id" => event.stripe_event_id})

    assert Accounts.get_organization!(org.id).plan == "team"
    assert %Subscription{status: "active"} = Repo.get_by!(Subscription, organization_id: org.id)
    assert %StripeEvent{processed_at: %DateTime{}} = Repo.get!(StripeEvent, event.id)
  end

  test "checkout.session.completed links the customer and syncs the plan", %{bypass: bypass} do
    stub_subscription(bypass, %{
      price_id: "price_pro_monthly_test",
      customer: "cus_from_checkout"
    })

    # A fresh org that has not been linked to a Stripe customer yet.
    org = organization_fixture()

    event =
      insert_event("checkout.session.completed", %{
        "id" => "cs_test_1",
        "object" => "checkout.session",
        "client_reference_id" => org.id,
        "customer" => "cus_from_checkout",
        "subscription" => @subscription_id
      })

    assert {:ok, _} =
             perform_job(StripeEventProcessor, %{"stripe_event_id" => event.stripe_event_id})

    org = Accounts.get_organization!(org.id)
    assert org.stripe_customer_id == "cus_from_checkout"
    assert org.plan == "pro"
  end

  test "already-processed events are skipped" do
    event = insert_event("customer.subscription.updated", %{"id" => @subscription_id})

    {:ok, _} =
      event
      |> Ecto.Changeset.change(processed_at: DateTime.utc_now())
      |> Repo.update()

    # No Bypass stub: any Stripe call would fail the test.
    assert :ok = perform_job(StripeEventProcessor, %{"stripe_event_id" => event.stripe_event_id})
  end

  test "unknown event ids cancel the job" do
    assert {:cancel, :event_not_found} =
             perform_job(StripeEventProcessor, %{"stripe_event_id" => "evt_missing"})
  end

  test "org-not-found returns an error so Oban retries", %{bypass: bypass} do
    stub_subscription(bypass, %{customer: "cus_nobody_has_this"})

    event = insert_event("customer.subscription.updated", %{"id" => @subscription_id})

    assert {:error, :organization_not_found} =
             perform_job(StripeEventProcessor, %{"stripe_event_id" => event.stripe_event_id})
  end
end
