defmodule Dust.Workers.BillingReconciliation do
  @moduledoc """
  Nightly safety net for missed or misordered webhooks: re-syncs every
  active subscription Stripe knows about, then re-syncs any local rows
  Stripe's active list didn't cover (canceled/past_due drift).
  """
  use Oban.Worker, queue: :billing, max_attempts: 3

  import Ecto.Query

  alias Dust.Billing.StripeConfig
  alias Dust.Billing.Subscription
  alias Dust.Repo

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    if StripeConfig.configured?() do
      reconcile()
    else
      :ok
    end
  end

  defp reconcile do
    with {:ok, stripe_ids} <- sync_active_from_stripe() do
      sync_local_leftovers(stripe_ids)
    end
  end

  defp sync_active_from_stripe(starting_after \\ nil, acc \\ MapSet.new()) do
    params =
      case starting_after do
        nil -> %{status: "active", limit: 100}
        cursor -> %{status: "active", limit: 100, starting_after: cursor}
      end

    with {:ok, %Stripe.List{data: subscriptions, has_more: has_more}} <-
           Stripe.Subscription.list(params) do
      Enum.each(subscriptions, &sync_one/1)
      acc = Enum.into(subscriptions, acc, & &1.id)

      case {has_more, List.last(subscriptions)} do
        {true, %Stripe.Subscription{id: last_id}} -> sync_active_from_stripe(last_id, acc)
        _ -> {:ok, acc}
      end
    end
  end

  defp sync_local_leftovers(seen_ids) do
    Subscription
    |> where([s], s.status in ^Subscription.entitled_statuses())
    |> Repo.all()
    |> Enum.reject(&MapSet.member?(seen_ids, &1.stripe_subscription_id))
    |> Enum.each(fn subscription ->
      case Dust.Billing.Stripe.sync_subscription_by_id(subscription.stripe_subscription_id) do
        {:ok, _} ->
          :ok

        {:error, reason} ->
          Logger.error(
            "Billing reconciliation failed for #{subscription.stripe_subscription_id}: #{inspect(reason)}"
          )
      end
    end)

    :ok
  end

  defp sync_one(%Stripe.Subscription{} = subscription) do
    case Dust.Billing.Stripe.sync_subscription(subscription) do
      {:ok, _} ->
        :ok

      {:error, reason} ->
        Logger.error("Billing reconciliation failed for #{subscription.id}: #{inspect(reason)}")
    end
  end
end
