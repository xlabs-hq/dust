defmodule DustWeb.Api.RollbackController do
  use DustWeb, :controller
  use Oaskit.Controller

  alias Dust.{Stores, Sync}
  alias DustWeb.Api.Refs
  alias DustWeb.ApiPrincipal

  action_fallback DustWeb.Api.FallbackController

  operation(:create,
    operation_id: "sync.rollback",
    summary: "Roll a store (or one path) back to a previous sequence number",
    description:
      "Rollback is a forward operation: it writes NEW ops that restore state to " <>
        "what it looked like at `to_seq`. The op log is never rewritten. Pass " <>
        "`path` to restore a single key; omit it to restore the whole store. " <>
        "Returns 409 if `to_seq` is older than the store's retention window.",
    tags: ["Sync"],
    parameters: [
      _: Refs.parameter("OrgSlug"),
      _: Refs.parameter("StoreName"),
      _: Refs.parameter("RequestId")
    ],
    request_body:
      {%{
         type: :object,
         properties: %{
           to_seq: %{type: :integer, minimum: 0},
           path: %{type: :string, description: "Restore only this key (optional)."}
         },
         required: [:to_seq]
       }, description: "Rollback target"},
    responses: [
      ok:
        {%{
           type: :object,
           properties: %{
             ok: %{type: :boolean},
             ops_written: %{type: :integer}
           },
           required: [:ok, :ops_written]
         }, description: "Rollback applied (ops_written 0 = state already matched)"},
      bad_request: Refs.bad_request(),
      unauthorized: Refs.unauthorized(),
      forbidden: Refs.forbidden(),
      not_found: Refs.not_found(),
      conflict:
        {%{
           type: :object,
           properties: %{error: %{type: :string, enum: ["beyond_retention", "no_ops"]}},
           required: [:error]
         }, description: "to_seq is outside the retention window"},
      too_many_requests: Refs.rate_limited()
    ]
  )

  def create(conn, %{"org" => org_slug, "store" => store_name} = params) do
    organization = conn.assigns.organization
    principal = conn.assigns.api_principal

    with :ok <- verify_org(organization, org_slug),
         {:ok, store} <- find_store(organization, store_name),
         :ok <- authorize_store(principal, store, "entries:write"),
         {:ok, to_seq} <- parse_int(params, "to_seq") do
      do_rollback(conn, store, to_seq, params["path"])
    end
  end

  defp do_rollback(conn, store, to_seq, nil) do
    case Sync.rollback(store.id, to_seq) do
      {:ok, ops_written} -> json(conn, %{ok: true, ops_written: ops_written})
      {:error, reason} -> retention_error(conn, reason)
    end
  end

  defp do_rollback(conn, store, to_seq, path) do
    case Sync.rollback(store.id, path, to_seq) do
      {:ok, :noop} -> json(conn, %{ok: true, ops_written: 0})
      {:ok, _op} -> json(conn, %{ok: true, ops_written: 1})
      {:error, reason} -> retention_error(conn, reason)
    end
  end

  defp retention_error(conn, reason) when reason in [:beyond_retention, :no_ops] do
    conn |> put_status(409) |> json(%{error: to_string(reason)})
  end

  defp retention_error(_conn, reason), do: {:error, reason}

  defp verify_org(organization, org_slug) do
    if organization.slug == org_slug, do: :ok, else: {:error, :org_mismatch}
  end

  defp find_store(organization, store_name) do
    case Stores.get_store_by_name(organization, store_name) do
      nil -> {:error, :not_found}
      store -> {:ok, store}
    end
  end

  defp authorize_store(principal, store, scope) do
    case ApiPrincipal.authorize_store(principal, store, scope) do
      :ok -> :ok
      {:error, _reason} -> {:error, :forbidden}
    end
  end

  defp parse_int(params, key) do
    case Map.get(params, key) do
      nil -> {:error, {:invalid_params, "#{key} is required"}}
      val when is_integer(val) -> {:ok, val}
      val when is_binary(val) -> parse_int_string(val, key)
      _ -> {:error, {:invalid_params, "#{key} must be an integer"}}
    end
  end

  defp parse_int_string(val, key) do
    case Integer.parse(val) do
      {int, ""} -> {:ok, int}
      _ -> {:error, {:invalid_params, "#{key} must be an integer"}}
    end
  end
end
