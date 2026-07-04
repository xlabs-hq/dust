defmodule Dust.Billing.Stripe do
  @moduledoc """
  Stripe billing: checkout/portal sessions, webhook event handling, and the
  local mirror of subscription state.

  Plan changes flow through exactly one pathway — a Stripe webhook event is
  recorded, an Oban worker calls `handle_event/1`, which re-fetches the live
  subscription from Stripe and applies it via `sync_subscription/1`. Checkout
  redirects never touch entitlements.
  """

  import Ecto.Query

  alias Dust.Accounts
  alias Dust.Accounts.Organization
  alias Dust.Billing.StripeConfig
  alias Dust.Billing.StripeEvent
  alias Dust.Billing.Subscription
  alias Dust.Repo

  require Logger

  @handled_event_types [
    "checkout.session.completed",
    "customer.subscription.created",
    "customer.subscription.updated",
    "customer.subscription.deleted"
  ]

  def handled_event_types, do: @handled_event_types

  # --- Sessions -------------------------------------------------------------

  @doc """
  Creates a Stripe Checkout session for upgrading `org` to `plan` on
  `interval` ("month" | "year"). Returns `{:ok, url}` to redirect to.

  Creates and links the Stripe customer first if the org has none, so that
  every later subscription webhook can resolve the org by customer id.
  """
  def checkout_session(%Organization{} = org, plan, interval, success_url, cancel_url) do
    with :ok <- ensure_configured(),
         {:ok, price_id} <- fetch_price_id(plan, interval),
         {:ok, org} <- ensure_customer(org),
         {:ok, session} <-
           Stripe.Checkout.Session.create(%{
             mode: "subscription",
             customer: org.stripe_customer_id,
             client_reference_id: org.id,
             line_items: [%{price: price_id, quantity: 1}],
             allow_promotion_codes: true,
             success_url: success_url,
             cancel_url: cancel_url
           }) do
      {:ok, session.url}
    end
  end

  @doc "Creates a Customer Portal session. Returns `{:ok, url}`."
  def portal_session(%Organization{} = org, return_url) do
    with :ok <- ensure_configured(),
         {:ok, customer_id} <- fetch_customer_id(org),
         {:ok, session} <-
           Stripe.BillingPortal.Session.create(%{
             customer: customer_id,
             return_url: return_url
           }) do
      {:ok, session.url}
    end
  end

  defp ensure_configured do
    if StripeConfig.configured?(), do: :ok, else: {:error, :not_configured}
  end

  defp fetch_price_id(plan, interval) do
    case StripeConfig.price_id(plan, interval) do
      nil -> {:error, :unknown_plan}
      price_id -> {:ok, price_id}
    end
  end

  defp fetch_customer_id(%Organization{stripe_customer_id: nil}), do: {:error, :no_customer}
  defp fetch_customer_id(%Organization{stripe_customer_id: id}), do: {:ok, id}

  defp ensure_customer(%Organization{stripe_customer_id: nil} = org) do
    with {:ok, customer} <-
           Stripe.Customer.create(%{
             name: org.name,
             metadata: %{"organization_id" => org.id, "organization_slug" => org.slug}
           }) do
      Accounts.link_stripe_customer(org, customer.id)
    end
  end

  defp ensure_customer(%Organization{} = org), do: {:ok, org}

  # --- Webhook events -------------------------------------------------------

  @doc """
  Records a received webhook event in the idempotency ledger.

  Returns `{:ok, :new, event}` for a first delivery and `{:ok, :duplicate}`
  when the event id has been seen before.
  """
  def record_event(stripe_event_id, type, payload) do
    %StripeEvent{}
    |> StripeEvent.changeset(%{stripe_event_id: stripe_event_id, type: type, payload: payload})
    |> Repo.insert(on_conflict: :nothing, conflict_target: :stripe_event_id)
    |> case do
      # on_conflict: :nothing returns the struct with a nil id when skipped
      {:ok, %StripeEvent{id: nil}} -> {:ok, :duplicate}
      {:ok, %StripeEvent{} = event} -> {:ok, :new, event}
      {:error, changeset} -> {:error, changeset}
    end
  end

  @doc """
  Applies a recorded webhook event. Idempotent: the live subscription is
  re-fetched from Stripe, so replays and out-of-order delivery are harmless.
  """
  def handle_event(%StripeEvent{type: "checkout.session.completed"} = event) do
    session = event.payload["data"]["object"]

    with {:ok, _org} <- link_customer_from_session(session) do
      case session["subscription"] do
        nil -> :ok
        subscription_id -> sync_subscription_by_id(subscription_id)
      end
    end
  end

  def handle_event(%StripeEvent{type: "customer.subscription." <> _} = event) do
    sync_subscription_by_id(event.payload["data"]["object"]["id"])
  end

  def handle_event(%StripeEvent{} = event) do
    Logger.info("Ignoring unhandled Stripe event type: #{event.type}")
    :ok
  end

  defp link_customer_from_session(%{
         "client_reference_id" => org_id,
         "customer" => customer_id
       })
       when is_binary(org_id) and is_binary(customer_id) do
    case Accounts.get_organization_by_stripe_customer_id(customer_id) do
      %Organization{} = org -> {:ok, org}
      nil -> Accounts.link_stripe_customer(Accounts.get_organization!(org_id), customer_id)
    end
  end

  defp link_customer_from_session(_session), do: {:error, :invalid_session}

  @doc "Fetches the live subscription from Stripe and applies it locally."
  def sync_subscription_by_id(subscription_id) when is_binary(subscription_id) do
    with {:ok, subscription} <- Stripe.Subscription.retrieve(subscription_id, %{}) do
      sync_subscription(subscription)
    end
  end

  def sync_subscription_by_id(_), do: {:error, :invalid_subscription_id}

  @doc """
  Upserts the local mirror of a Stripe subscription and applies the derived
  plan to the owning organization through `Organization.plan_changeset/2`.
  """
  def sync_subscription(%Stripe.Subscription{} = subscription) do
    case Accounts.get_organization_by_stripe_customer_id(customer_id(subscription)) do
      nil ->
        # subscription.created can race checkout.session.completed; Oban
        # retries until the customer link lands.
        {:error, :organization_not_found}

      %Organization{} = org ->
        price = primary_price(subscription)

        attrs = %{
          stripe_subscription_id: subscription.id,
          status: subscription.status,
          price_id: price && price.id,
          plan: plan_for(subscription, price),
          interval: price && price.recurring && price.recurring.interval,
          current_period_end: period_end(subscription),
          cancel_at_period_end: subscription.cancel_at_period_end,
          organization_id: org.id
        }

        Repo.transact(fn ->
          with {:ok, record} <- upsert_subscription(org, attrs),
               {:ok, _org} <- apply_plan(org, effective_plan(subscription, price)) do
            {:ok, record}
          end
        end)
    end
  end

  defp upsert_subscription(%Organization{} = org, attrs) do
    case Repo.get_by(Subscription, organization_id: org.id) do
      nil ->
        %Subscription{organization_id: org.id}
        |> Subscription.changeset(attrs)
        |> Repo.insert()

      %Subscription{} = existing ->
        existing
        |> Subscription.changeset(attrs)
        |> Repo.update()
    end
  end

  defp apply_plan(%Organization{plan: plan} = _org, plan), do: {:ok, :unchanged}

  defp apply_plan(%Organization{} = org, nil) do
    Logger.error(
      "Stripe subscription for org #{org.slug} has an unknown price; leaving plan #{org.plan} untouched"
    )

    {:ok, :unknown_price}
  end

  defp apply_plan(%Organization{} = org, plan) do
    Logger.info("Billing: changing org #{org.slug} plan #{org.plan} -> #{plan}")
    Accounts.update_organization_plan(org, plan)
  end

  # The plan this subscription's price refers to, regardless of status.
  defp plan_for(_subscription, nil), do: nil

  defp plan_for(_subscription, price) do
    case StripeConfig.plan_for_price(price.id) do
      {:ok, plan} -> plan
      :error -> nil
    end
  end

  # The plan the org is entitled to right now. `past_due` keeps the paid plan
  # while Stripe Smart Retries run; terminal statuses drop to free. An
  # entitled subscription with an unknown price yields nil (leave untouched).
  defp effective_plan(subscription, price) do
    if subscription.status in Subscription.entitled_statuses() do
      plan_for(subscription, price)
    else
      "free"
    end
  end

  defp customer_id(%Stripe.Subscription{customer: customer}) when is_binary(customer),
    do: customer

  defp customer_id(%Stripe.Subscription{customer: %{id: id}}), do: id

  defp primary_price(%Stripe.Subscription{items: %Stripe.List{data: [item | _]}}),
    do: item.price

  defp primary_price(_subscription), do: nil

  # current_period_end lives on the subscription item in current API versions
  defp period_end(%Stripe.Subscription{items: %Stripe.List{data: [item | _]}})
       when is_integer(item.current_period_end) do
    DateTime.from_unix!(item.current_period_end)
  end

  defp period_end(_subscription), do: nil

  # --- Reads ----------------------------------------------------------------

  @doc "The current billing subscription mirror for an organization, if any."
  def get_subscription(%Organization{id: org_id}) do
    Repo.one(from s in Subscription, where: s.organization_id == ^org_id)
  end
end
