defmodule DustWeb.StripeWebhookController do
  @moduledoc """
  Receives Stripe webhooks: verify the signature against the raw body,
  record the event in the idempotency ledger, enqueue processing, ack fast.
  All actual state changes happen in `Dust.Workers.StripeEventProcessor`.
  """
  use DustWeb, :controller

  alias Dust.Billing.StripeConfig

  require Logger

  def create(conn, _params) do
    with {:ok, secret} <- webhook_secret(),
         {:ok, raw_body} <- raw_body(conn),
         {:ok, signature} <- signature_header(conn),
         {:ok, event} <- Stripe.Webhook.construct_event(raw_body, signature, secret),
         {:ok, payload} <- Jason.decode(raw_body) do
      record_and_enqueue(event, payload)
      send_resp(conn, 200, "ok")
    else
      {:error, reason} ->
        Logger.warning("Rejected Stripe webhook: #{inspect(reason)}")
        send_resp(conn, 400, "invalid")
    end
  end

  defp record_and_enqueue(event, payload) do
    case Dust.Billing.Stripe.record_event(event.id, event.type, payload) do
      {:ok, :new, _record} ->
        %{"stripe_event_id" => event.id}
        |> Dust.Workers.StripeEventProcessor.new()
        |> Oban.insert()

      {:ok, :duplicate} ->
        Logger.info("Duplicate Stripe webhook delivery for #{event.id}; ignoring")
        :ok

      {:error, changeset} ->
        Logger.error("Failed to record Stripe event #{event.id}: #{inspect(changeset.errors)}")
        :ok
    end
  end

  defp webhook_secret do
    case StripeConfig.webhook_secret() do
      nil -> {:error, :webhook_not_configured}
      secret -> {:ok, secret}
    end
  end

  defp raw_body(conn) do
    case conn.private[:raw_body] do
      raw when is_binary(raw) -> {:ok, raw}
      nil -> {:error, :missing_raw_body}
    end
  end

  defp signature_header(conn) do
    case get_req_header(conn, "stripe-signature") do
      [signature | _] -> {:ok, signature}
      [] -> {:error, :missing_signature_header}
    end
  end
end
