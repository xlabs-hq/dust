defmodule Dust.Billing.Subscription do
  use Dust.Schema

  import Ecto.Changeset

  @statuses ~w(active trialing past_due canceled unpaid incomplete incomplete_expired paused)

  schema "billing_subscriptions" do
    field :stripe_subscription_id, :string
    field :status, :string
    field :price_id, :string
    field :plan, :string
    field :interval, :string
    field :current_period_end, :utc_datetime_usec
    field :cancel_at_period_end, :boolean, default: false

    belongs_to :organization, Dust.Accounts.Organization

    timestamps()
  end

  @doc """
  Changeset for upserting the mirror of a Stripe subscription.

  `organization_id` is set explicitly by the caller, never cast.
  """
  def changeset(subscription, attrs) do
    subscription
    |> cast(attrs, [
      :stripe_subscription_id,
      :status,
      :price_id,
      :plan,
      :interval,
      :current_period_end,
      :cancel_at_period_end
    ])
    |> validate_required([:stripe_subscription_id, :status])
    |> validate_inclusion(:status, @statuses)
    |> unique_constraint(:stripe_subscription_id)
    |> unique_constraint(:organization_id)
  end

  @doc "Statuses during which the paid plan's entitlements are kept."
  def entitled_statuses, do: ~w(active trialing past_due)
end
