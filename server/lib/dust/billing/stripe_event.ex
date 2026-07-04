defmodule Dust.Billing.StripeEvent do
  @moduledoc """
  Idempotency ledger for received Stripe webhook events.

  The unique index on `stripe_event_id` makes duplicate webhook deliveries
  no-ops; `processed_at` is set once the Oban worker has applied the event.
  """
  use Dust.Schema

  import Ecto.Changeset

  schema "stripe_events" do
    field :stripe_event_id, :string
    field :type, :string
    field :payload, :map
    field :processed_at, :utc_datetime_usec

    timestamps()
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [:stripe_event_id, :type, :payload])
    |> validate_required([:stripe_event_id, :type, :payload])
    |> unique_constraint(:stripe_event_id)
  end
end
