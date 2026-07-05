defmodule Dust.Repo.Migrations.AddStoreIntegrityAlerts do
  use Ecto.Migration

  def change do
    alter table(:stores) do
      add :integrity_alert_at, :utc_datetime_usec
      add :integrity_note, :string
    end
  end
end
