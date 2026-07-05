defmodule DustWeb.MemberController do
  use DustWeb, :controller

  alias Dust.Accounts

  def update(conn, %{"id" => id, "role" => role}) do
    scope = conn.assigns.current_scope

    with :ok <- require_admin(scope),
         {:ok, membership} <- Accounts.get_membership_in_org(scope.organization, id),
         {:ok, _} <- Accounts.update_member_role(membership, role) do
      conn
      |> put_flash(:info, "Role updated")
      |> redirect(to: settings_path(scope))
    else
      {:error, :last_owner} ->
        conn
        |> put_flash(:error, "An organization needs at least one owner.")
        |> redirect(to: settings_path(scope))

      {:error, _} ->
        conn
        |> put_flash(:error, "Could not update the member.")
        |> redirect(to: settings_path(scope))
    end
  end

  def delete(conn, %{"id" => id}) do
    scope = conn.assigns.current_scope

    with :ok <- require_admin(scope),
         {:ok, membership} <- Accounts.get_membership_in_org(scope.organization, id),
         {:ok, _} <- Accounts.remove_member(membership) do
      conn
      |> put_flash(:info, "Member removed")
      |> redirect(to: settings_path(scope))
    else
      {:error, :last_owner} ->
        conn
        |> put_flash(:error, "An organization needs at least one owner.")
        |> redirect(to: settings_path(scope))

      {:error, _} ->
        conn
        |> put_flash(:error, "Could not remove the member.")
        |> redirect(to: settings_path(scope))
    end
  end

  defp require_admin(scope) do
    case Accounts.get_organization_membership(scope.user, scope.organization) do
      %{role: role} when role in [:owner, :admin] -> :ok
      _ -> {:error, :forbidden}
    end
  end

  defp settings_path(scope), do: "/#{scope.organization.slug}/settings"
end
