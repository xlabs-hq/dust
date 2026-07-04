defmodule Dust.Workers.StripeEventProcessor do
  @moduledoc """
  Applies a recorded Stripe webhook event. The controller only records and
  enqueues; this worker is the single pathway through which billing events
  change local state. Retries cover transient Stripe API failures and the
  subscription-created-before-customer-linked race.
  """
  use Oban.Worker, queue: :billing, max_attempts: 10

  alias Dust.Billing.StripeEvent
  alias Dust.Repo

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"stripe_event_id" => stripe_event_id}}) do
    case Repo.get_by(StripeEvent, stripe_event_id: stripe_event_id) do
      nil ->
        {:cancel, :event_not_found}

      %StripeEvent{processed_at: %DateTime{}} ->
        :ok

      %StripeEvent{} = event ->
        with {:ok, _result} <- normalize(Dust.Billing.Stripe.handle_event(event)) do
          event
          |> Ecto.Changeset.change(processed_at: DateTime.utc_now())
          |> Repo.update()
        end
    end
  end

  defp normalize(:ok), do: {:ok, :done}
  defp normalize({:ok, result}), do: {:ok, result}
  defp normalize(other), do: other
end
