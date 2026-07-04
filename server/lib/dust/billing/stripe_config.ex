defmodule Dust.Billing.StripeConfig do
  @moduledoc """
  Runtime configuration for Stripe billing.

  All values come from `config :dust, Dust.Billing.StripeConfig` (set in
  runtime.exs from env vars). Billing is optional: when unconfigured the
  billing UI shows an unavailable state and the webhook endpoint rejects
  requests, but nothing else in the app is affected.
  """

  def configured? do
    secret_key() != nil and webhook_secret() != nil and price_ids() != %{}
  end

  def secret_key, do: get(:secret_key)

  def webhook_secret, do: get(:webhook_secret)

  @doc """
  Map of `{plan, interval}` to Stripe price id, e.g.
  `%{{"pro", "month"} => "price_123", ...}`. Unset prices are omitted.
  """
  def price_ids do
    [
      {{"pro", "month"}, get(:price_pro_monthly)},
      {{"pro", "year"}, get(:price_pro_yearly)},
      {{"team", "month"}, get(:price_team_monthly)},
      {{"team", "year"}, get(:price_team_yearly)}
    ]
    |> Enum.reject(fn {_key, id} -> id in [nil, ""] end)
    |> Map.new()
  end

  @doc "Looks up the Stripe price id for a plan/interval pair."
  def price_id(plan, interval), do: Map.get(price_ids(), {plan, interval})

  @doc """
  Reverse lookup: which plan a Stripe price id grants. Returns
  `{:ok, plan}` or `:error` for unknown prices.
  """
  def plan_for_price(price_id) when is_binary(price_id) do
    price_ids()
    |> Enum.find(fn {_key, id} -> id == price_id end)
    |> case do
      {{plan, _interval}, _id} -> {:ok, plan}
      nil -> :error
    end
  end

  def plan_for_price(_), do: :error

  defp get(key) do
    :dust
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key)
  end
end
