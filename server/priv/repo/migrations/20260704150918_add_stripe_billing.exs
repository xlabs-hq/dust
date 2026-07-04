defmodule Dust.Repo.Migrations.AddStripeBilling do
  use Ecto.Migration

  def change do
    alter table(:organizations) do
      add :stripe_customer_id, :string
    end

    create unique_index(:organizations, [:stripe_customer_id])

    create table(:billing_subscriptions, primary_key: false) do
      add :id, :binary_id, primary_key: true, default: fragment("uuidv7()")
      add :stripe_subscription_id, :string, null: false
      add :status, :string, null: false
      add :price_id, :string
      add :plan, :string
      add :interval, :string
      add :current_period_end, :utc_datetime_usec
      add :cancel_at_period_end, :boolean, null: false, default: false

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:billing_subscriptions, [:organization_id])
    create unique_index(:billing_subscriptions, [:stripe_subscription_id])

    create table(:stripe_events, primary_key: false) do
      add :id, :binary_id, primary_key: true, default: fragment("uuidv7()")
      add :stripe_event_id, :string, null: false
      add :type, :string, null: false
      add :payload, :map, null: false
      add :processed_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:stripe_events, [:stripe_event_id])
    create index(:stripe_events, [:processed_at])
  end
end
