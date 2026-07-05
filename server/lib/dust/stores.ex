defmodule Dust.Stores do
  import Ecto.Query
  alias Dust.AccessTokens
  alias Dust.Repo
  alias Dust.Stores.{Device, Store}

  require Logger

  # Stores

  def create_store(organization, attrs) do
    case Dust.Billing.Limits.check_store_count(organization) do
      :ok ->
        attrs = maybe_set_expires_at(attrs)

        case %Store{}
             |> Store.changeset(Map.put(attrs, :organization_id, organization.id))
             |> Repo.insert() do
          {:ok, store} ->
            Dust.Sync.StoreDB.ensure_created(store.id)
            {:ok, store}

          error ->
            error
        end

      {:error, :limit_exceeded, _} = error ->
        error
    end
  end

  defp maybe_set_expires_at(%{ttl: ttl} = attrs) when is_integer(ttl) and ttl > 0 do
    expires_at =
      DateTime.utc_now() |> DateTime.add(ttl, :second) |> DateTime.truncate(:microsecond)

    attrs |> Map.delete(:ttl) |> Map.put(:expires_at, expires_at)
  end

  defp maybe_set_expires_at(%{"ttl" => ttl} = attrs) when is_integer(ttl) and ttl > 0 do
    expires_at =
      DateTime.utc_now() |> DateTime.add(ttl, :second) |> DateTime.truncate(:microsecond)

    attrs |> Map.delete("ttl") |> Map.put(:expires_at, expires_at)
  end

  defp maybe_set_expires_at(attrs), do: attrs

  def get_store!(id), do: Repo.get!(Store, id)

  def store_count(organization) do
    from(s in Store,
      where: s.organization_id == ^organization.id and s.status == :active,
      select: count()
    )
    |> Repo.one()
  end

  def list_stores(organization) do
    from(s in Store,
      where: s.organization_id == ^organization.id,
      order_by: s.name
    )
    |> Repo.all()
  end

  def get_store_by_org_and_name!(organization, name) do
    Repo.one!(
      from(s in Store,
        where: s.organization_id == ^organization.id and s.name == ^name and s.status == :active
      )
    )
  end

  def get_store_by_name(organization, name) do
    Repo.one(
      from(s in Store,
        where: s.organization_id == ^organization.id and s.name == ^name and s.status == :active
      )
    )
  end

  def get_store_by_full_name(full_name) do
    case String.split(full_name, "/", parts: 2) do
      [org_slug, store_name] ->
        from(s in Store,
          join: o in assoc(s, :organization),
          where: o.slug == ^org_slug and s.name == ^store_name and s.status == :active,
          preload: [:organization]
        )
        |> Repo.one()

      _ ->
        nil
    end
  end

  # Tokens

  def create_store_token(store, attrs) do
    AccessTokens.create_store_token(store, attrs)
  end

  def authenticate_token(raw_token), do: AccessTokens.authenticate_token(raw_token)

  def list_org_tokens(organization), do: AccessTokens.list_org_tokens(organization)

  def list_store_tokens(store_id), do: AccessTokens.list_store_tokens(store_id)

  def get_token!(id), do: AccessTokens.get_token!(id)

  def revoke_token(token_id), do: AccessTokens.revoke_token(token_id)

  def revoke_token_in_org(token_id, organization),
    do: AccessTokens.revoke_token_in_org(token_id, organization)

  @doc """
  Revoke a token, but only if it belongs to the given store. Returns
  `{:error, :forbidden}` if the token exists in the same org but a
  different store, and `{:error, :not_found}` if the id is unknown.
  """
  def revoke_token_in_store(token_id, store_id) do
    AccessTokens.revoke_token_in_store(token_id, store_id)
  end

  def get_org_stats(organization) do
    stats =
      from(s in Store,
        where: s.organization_id == ^organization.id,
        select: %{
          stores: count(s.id),
          entries: coalesce(sum(s.entry_count), 0)
        }
      )
      |> Repo.one()

    tokens_count =
      from(t in AccessTokens.Token,
        where: t.organization_id == ^organization.id,
        where: is_nil(t.revoked_at),
        select: count(t.id)
      )
      |> Repo.one()

    %{stores: stats.stores, tokens: tokens_count, entries: stats.entries}
  end

  @doc """
  Usage figures the dashboard compares against plan limits: store count,
  total file storage, and the store closest to the per-store key limit.
  """
  def usage_summary(organization) do
    base = from(s in Store, where: s.organization_id == ^organization.id)

    totals =
      base
      |> select([s], %{
        stores: count(s.id),
        storage_bytes: coalesce(sum(s.file_storage_bytes), 0)
      })
      |> Repo.one()

    largest =
      base
      |> order_by([s], desc: s.entry_count)
      |> limit(1)
      |> select([s], %{name: s.name, entry_count: s.entry_count})
      |> Repo.one()

    Map.put(totals, :largest_store, largest)
  end

  @doc """
  Permanently delete a store: its Postgres row (tokens, webhooks, and
  counters cascade), its SQLite data file, and its writer process. The
  store must have been loaded via the owning organization.

  Order matters: the row goes first so an in-flight write can't restart
  the writer and recreate the data file — a restarting writer resolves
  its path through the (now missing) row and refuses to open.
  """
  def delete_store(%Store{} = store, %Dust.Accounts.Organization{} = org) do
    db_path = Dust.Sync.StoreDB.path(org.slug, store.name)

    with {:ok, _} <- Repo.delete(store) do
      Dust.Sync.Writer.stop(store.id)
      remove_store_files(db_path)
      :ok
    end
  end

  defp remove_store_files(db_path) do
    for path <- [db_path, db_path <> "-wal", db_path <> "-shm"] do
      case File.rm(path) do
        :ok ->
          :ok

        {:error, :enoent} ->
          :ok

        {:error, reason} ->
          Logger.error("Could not remove store data file #{path}: #{inspect(reason)}")
      end
    end
  end

  # Data integrity

  @doc """
  The high-water seq Postgres has seen for this store. Used by the
  Writer's seq-regression guard; 0 when the store row is missing.
  """
  def persisted_current_seq(store_id) do
    from(s in Store, where: s.id == ^store_id, select: s.current_seq)
    |> Repo.one() || 0
  end

  @doc """
  Flag a store as having a data-integrity problem (lost/replaced data
  file). Keeps the first alert's timestamp and note if one is already
  outstanding, so the operator sees when the problem began.
  """
  def flag_integrity_alert(store_id, note) do
    from(s in Store, where: s.id == ^store_id and is_nil(s.integrity_alert_at))
    |> Repo.update_all(set: [integrity_alert_at: DateTime.utc_now(), integrity_note: note])

    :ok
  end

  @doc "Clear an integrity alert after the operator has reviewed it."
  def acknowledge_integrity_alert(%Store{} = store) do
    store
    |> Ecto.Changeset.change(integrity_alert_at: nil, integrity_note: nil)
    |> Repo.update()
  end

  @doc "Count of stores with an outstanding integrity alert."
  def count_integrity_alerts do
    from(s in Store, where: not is_nil(s.integrity_alert_at))
    |> Repo.aggregate(:count)
  end

  # Devices

  @doc "Map of device_id => name for the given device ids."
  def device_names(device_ids) when is_list(device_ids) do
    from(d in Device,
      where: d.device_id in ^device_ids,
      select: {d.device_id, d.name}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Set a human-readable name for a device. Device ids are client-generated
  UUIDs, so cross-org collisions are not a practical concern; the name is
  cosmetic display metadata.
  """
  def rename_device(device_id, name) do
    case Repo.get_by(Device, device_id: device_id) do
      nil ->
        {:error, :not_found}

      device ->
        device
        |> Device.changeset(%{name: name})
        |> Repo.update()
    end
  end

  def ensure_device(device_id, user_id \\ nil) do
    case Repo.get_by(Device, device_id: device_id) do
      nil ->
        %Device{}
        |> Device.changeset(%{
          device_id: device_id,
          user_id: user_id,
          last_seen_at: DateTime.utc_now()
        })
        |> Repo.insert()

      device ->
        device
        |> Ecto.Changeset.change(last_seen_at: DateTime.utc_now())
        |> Repo.update()
    end
  end
end
