defmodule Dust.Repo.Migrations.AddStoreBackupTracking do
  use Ecto.Migration

  def change do
    alter table(:stores) do
      add :last_backup_seq, :bigint, null: false, default: 0
      add :last_backup_at, :utc_datetime_usec
    end
  end
end
