defmodule DustWeb.McpSessionController do
  use DustWeb, :controller

  alias Dust.MCP.Sessions

  def delete(conn, %{"id" => id}) do
    scope = conn.assigns.current_scope

    with {:ok, session} <- Sessions.get_user_session(scope.user.id, id),
         {:ok, _} <- Sessions.invalidate(session) do
      conn
      |> put_flash(:info, "MCP client disconnected")
      |> redirect(to: "/#{scope.organization.slug}/settings")
    else
      _ ->
        conn
        |> put_flash(:error, "Could not disconnect that client.")
        |> redirect(to: "/#{scope.organization.slug}/settings")
    end
  end
end
