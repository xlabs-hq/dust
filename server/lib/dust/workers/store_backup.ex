defmodule Dust.Workers.StoreBackup do
  @moduledoc """
  Hourly snapshot backups of per-store SQLite files to object storage.
  No-ops when `Dust.Backups` is unconfigured (dev, self-hosters who
  handle backups at the infrastructure layer).
  """
  use Oban.Worker, queue: :default, max_attempts: 3

  alias Dust.Backups

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    if Backups.configured?() do
      {:ok, _summary} = Backups.run()
      :ok
    else
      :ok
    end
  end
end
