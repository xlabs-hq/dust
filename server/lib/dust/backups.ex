defmodule Dust.Backups do
  @moduledoc """
  Per-store SQLite snapshot backups to S3-compatible object storage
  (Hetzner Object Storage in production).

  Each backup is an online-consistent `VACUUM INTO` snapshot of the
  store's database, gzipped and uploaded to
  `stores/<org-slug>/<store-name>/<utc-stamp>.db.gz`. Retention keeps the
  newest N objects per store. Restore is the reverse: download, gunzip
  into `STORE_DATA_DIR/<org>/<store>.db` — the Writer's seq-regression
  guard fast-forwards the seq floor and flags the store automatically.

  Configuration (`config :dust, Dust.Backups`) is optional; everything
  no-ops when unset.
  """

  import Ecto.Query

  alias Dust.Repo
  alias Dust.Stores.Store
  alias Dust.Sync.StoreDB

  require Logger

  @default_keep 48

  def configured? do
    settings = settings()

    Enum.all?(
      [:endpoint, :region, :access_key_id, :secret_access_key],
      fn key -> is_binary(settings[key]) and settings[key] != "" end
    )
  end

  @doc """
  Back up every active store whose seq advanced since its last backup.
  Returns `{:ok, %{backed_up: n, skipped: n, failed: n}}`.
  """
  def run do
    stores =
      Store
      |> where([s], s.status == :active)
      |> where([s], s.current_seq > s.last_backup_seq)
      |> preload(:organization)
      |> Repo.all()

    results = Enum.map(stores, &backup_store/1)

    summary = %{
      backed_up: Enum.count(results, &match?({:ok, _}, &1)),
      skipped: Enum.count(results, &(&1 == :skipped)),
      failed: Enum.count(results, &match?({:error, _}, &1))
    }

    if summary.failed > 0 do
      Logger.error("Store backup run finished with failures: #{inspect(summary)}")
    else
      Logger.info("Store backup run finished: #{inspect(summary)}")
    end

    {:ok, summary}
  end

  @doc """
  Snapshot one store and upload it. Skips stores whose data file does not
  exist locally. The store must have `:organization` preloaded.
  """
  def backup_store(%Store{} = store) do
    db_path = StoreDB.path(store.organization.slug, store.name)

    if File.exists?(db_path) do
      with {:ok, snapshot} <- snapshot_to_tmp(db_path),
           key = object_key(store, DateTime.utc_now()),
           :ok <- upload(key, :zlib.gzip(snapshot)),
           :ok <- prune(store) do
        mark_backed_up(store)
        {:ok, key}
      else
        {:error, reason} = error ->
          Logger.error(
            "Store backup failed — store: #{store.organization.slug}/#{store.name}, " <>
              "reason: #{inspect(reason)}"
          )

          error
      end
    else
      :skipped
    end
  end

  @doc "List backup object keys for a store, newest first."
  def list_backups(%Store{} = store) do
    prefix = "stores/#{store.organization.slug}/#{store.name}/"

    with {:ok, keys} <- list_objects(prefix) do
      {:ok, Enum.sort(keys, :desc)}
    end
  end

  # -- snapshot --------------------------------------------------------------

  defp snapshot_to_tmp(db_path) do
    tmp = Path.join(System.tmp_dir!(), "dust-backup-#{System.unique_integer([:positive])}.db")

    {:ok, conn} = Exqlite.Sqlite3.open(db_path)
    result = Exqlite.Sqlite3.execute(conn, "VACUUM INTO '#{tmp}'")
    :ok = Exqlite.Sqlite3.close(conn)

    case result do
      :ok ->
        data = File.read!(tmp)
        File.rm(tmp)
        {:ok, data}

      {:error, reason} ->
        File.rm(tmp)
        {:error, {:vacuum_failed, reason}}
    end
  end

  defp object_key(store, now) do
    stamp = Calendar.strftime(now, "%Y%m%dT%H%M%S.%fZ")
    "stores/#{store.organization.slug}/#{store.name}/#{stamp}.db.gz"
  end

  defp mark_backed_up(store) do
    Store
    |> where([s], s.id == ^store.id)
    |> Repo.update_all(
      set: [last_backup_seq: store.current_seq, last_backup_at: DateTime.utc_now()]
    )

    :ok
  end

  # -- object storage --------------------------------------------------------

  defp upload(key, body) do
    case request(:put, key, body: body, headers: [{"content-type", "application/gzip"}]) do
      {:ok, %Req.Response{status: status}} when status in 200..299 -> :ok
      {:ok, %Req.Response{status: status}} -> {:error, {:upload_failed, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp prune(store) do
    keep = settings()[:keep] || @default_keep

    with {:ok, keys} <- list_backups(store) do
      keys
      |> Enum.drop(keep)
      |> Enum.each(fn key ->
        case request(:delete, key, []) do
          {:ok, %Req.Response{status: status}} when status in 200..299 ->
            :ok

          other ->
            Logger.error("Backup prune failed for #{key}: #{inspect(other)}")
        end
      end)

      :ok
    end
  end

  defp list_objects(prefix) do
    case request(:get, "", params: [{"list-type", "2"}, {"prefix", prefix}]) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        # Our keys contain no XML-special characters, so a scan over the
        # ListObjectsV2 response avoids an XML parser dependency.
        keys =
          ~r/<Key>([^<]+)<\/Key>/
          |> Regex.scan(to_string(body), capture: :all_but_first)
          |> Enum.map(fn [key] -> key end)

        {:ok, keys}

      {:ok, %Req.Response{status: status}} ->
        {:error, {:list_failed, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp request(method, key, opts) do
    settings = settings()
    endpoint = String.trim_trailing(settings[:endpoint], "/")
    url = if key == "", do: endpoint <> "/", else: endpoint <> "/" <> key

    Req.request(
      [
        method: method,
        url: url,
        retry: false,
        aws_sigv4: [
          access_key_id: settings[:access_key_id],
          secret_access_key: settings[:secret_access_key],
          region: settings[:region],
          service: :s3
        ]
      ] ++ opts
    )
  end

  defp settings, do: Application.get_env(:dust, __MODULE__, [])
end
