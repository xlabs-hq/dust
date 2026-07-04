defmodule DustWeb.BillingController do
  @moduledoc """
  Creates Stripe Checkout and Customer Portal sessions and returns their
  URLs for the client to redirect to. Entitlements are never changed here —
  that happens only in the webhook pipeline.
  """
  use DustWeb, :controller

  require Logger

  def checkout(conn, %{"plan" => plan, "interval" => interval})
      when plan in ["pro", "team"] and interval in ["month", "year"] do
    org = conn.assigns.current_scope.organization
    settings_url = url(~p"/#{org.slug}/settings")

    case Dust.Billing.Stripe.checkout_session(
           org,
           plan,
           interval,
           settings_url <> "?billing=success",
           settings_url
         ) do
      {:ok, checkout_url} ->
        json(conn, %{url: checkout_url})

      {:error, reason} ->
        Logger.error("Failed to create checkout session for #{org.slug}: #{inspect(reason)}")

        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Could not start checkout. Please try again."})
    end
  end

  def checkout(conn, _params) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{error: "Unknown plan or interval."})
  end

  def portal(conn, _params) do
    org = conn.assigns.current_scope.organization

    case Dust.Billing.Stripe.portal_session(org, url(~p"/#{org.slug}/settings")) do
      {:ok, portal_url} ->
        json(conn, %{url: portal_url})

      {:error, reason} ->
        Logger.error("Failed to create portal session for #{org.slug}: #{inspect(reason)}")

        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Could not open the billing portal. Please try again."})
    end
  end
end
