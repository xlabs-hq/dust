defmodule Dust.Webhooks do
  import Ecto.Query
  alias Dust.Repo
  alias Dust.Webhooks.{Webhook, DeliveryLog}

  def create_webhook(store, attrs) do
    secret = generate_secret()

    %Webhook{}
    |> Webhook.changeset(Map.put(attrs, :store_id, store.id))
    |> Ecto.Changeset.put_change(:secret, secret)
    |> Repo.insert()
  end

  def list_webhooks(store) do
    from(w in Webhook, where: w.store_id == ^store.id, order_by: [desc: :inserted_at])
    |> Repo.all()
  end

  def get_webhook!(id), do: Repo.get!(Webhook, id)

  def get_webhook(webhook_id, store_id) do
    case Repo.get_by(Webhook, id: webhook_id, store_id: store_id) do
      nil -> {:error, :not_found}
      webhook -> {:ok, webhook}
    end
  end

  def delete_webhook(webhook_id, store_id) do
    case Repo.get_by(Webhook, id: webhook_id, store_id: store_id) do
      nil ->
        {:error, :not_found}

      webhook ->
        case Repo.delete(webhook) do
          {:ok, _} -> :ok
          {:error, _} = err -> err
        end
    end
  end

  def active_webhooks_for_store(store_id) do
    from(w in Webhook, where: w.store_id == ^store_id and w.active == true)
    |> Repo.all()
  end

  def mark_delivered(webhook_id, _store_seq) do
    advance_contiguous_cursor(webhook_id)
  end

  defp advance_contiguous_cursor(webhook_id) do
    webhook = Repo.get!(Webhook, webhook_id)
    current = webhook.last_delivered_seq

    # Find distinct successful delivery seqs above the current cursor
    successful_seqs =
      from(d in DeliveryLog,
        where:
          d.webhook_id == ^webhook_id and
            d.store_seq > ^current and
            d.status_code >= 200 and d.status_code < 300,
        distinct: true,
        order_by: [asc: :store_seq],
        select: d.store_seq
      )
      |> Repo.all()

    # Walk forward to find highest contiguous seq
    new_cursor =
      Enum.reduce_while(successful_seqs, current, fn seq, cursor ->
        if seq == cursor + 1 do
          {:cont, seq}
        else
          {:halt, cursor}
        end
      end)

    if new_cursor > current do
      from(w in Webhook, where: w.id == ^webhook_id and w.last_delivered_seq < ^new_cursor)
      |> Repo.update_all(set: [last_delivered_seq: new_cursor, failure_count: 0])
    end
  end

  def mark_failed(webhook_id) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    from(w in Webhook,
      where: w.id == ^webhook_id,
      update: [
        set: [
          failure_count: fragment("? + 1", w.failure_count),
          active:
            fragment("CASE WHEN ? + 1 >= 5 THEN false ELSE ? END", w.failure_count, w.active),
          updated_at: ^now
        ]
      ]
    )
    |> Repo.update_all([])
  end

  def reactivate(webhook_id) do
    from(w in Webhook, where: w.id == ^webhook_id)
    |> Repo.update_all(set: [active: true, failure_count: 0])
  end

  @doc "Endpoint counts for an organization: total and failing/disabled."
  def org_health(organization) do
    from(w in Webhook,
      join: s in Dust.Stores.Store,
      on: s.id == w.store_id,
      where: s.organization_id == ^organization.id,
      select: %{
        total: count(w.id),
        failing: filter(count(w.id), w.failure_count > 0 or w.active == false)
      }
    )
    |> Repo.one()
  end

  @doc "Update a webhook's URL."
  def update_webhook_url(webhook_id, store_id, url) do
    case get_webhook(webhook_id, store_id) do
      {:ok, webhook} ->
        webhook
        |> Webhook.changeset(%{url: url, store_id: store_id})
        |> Repo.update()

      error ->
        error
    end
  end

  def record_delivery(webhook_id, attrs) do
    %DeliveryLog{
      webhook_id: webhook_id,
      store_seq: attrs.store_seq,
      status_code: attrs[:status_code],
      response_ms: attrs[:response_ms],
      error: attrs[:error],
      attempted_at: DateTime.utc_now() |> DateTime.truncate(:microsecond)
    }
    |> Repo.insert()
  end

  def list_deliveries(webhook_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 20)

    from(d in DeliveryLog,
      where: d.webhook_id == ^webhook_id,
      order_by: [desc: :attempted_at],
      limit: ^limit
    )
    |> Repo.all()
  end

  def webhooks_needing_catchup do
    from(w in Webhook,
      join: s in assoc(w, :store),
      where: w.active == true and w.last_delivered_seq < s.current_seq,
      preload: [store: {s, :organization}]
    )
    |> Repo.all()
  end

  def enqueue_deliveries(store_id, event) do
    webhooks = active_webhooks_for_store(store_id)

    Enum.each(webhooks, fn webhook ->
      %{webhook_id: webhook.id, event: event}
      |> Dust.Webhooks.DeliveryWorker.new()
      |> Oban.insert()
    end)
  end

  defp generate_secret do
    "whsec_" <> (:crypto.strong_rand_bytes(32) |> Base.encode16(case: :lower))
  end
end
