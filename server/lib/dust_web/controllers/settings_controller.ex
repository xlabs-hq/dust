defmodule DustWeb.SettingsController do
  use DustWeb, :controller

  def index(conn, _params) do
    scope = conn.assigns.current_scope
    org = scope.organization
    memberships = Dust.Accounts.list_organization_members(org)

    conn
    |> assign(:page_title, "Settings")
    |> render_inertia("Settings/Index", %{
      organization: %{
        id: org.id,
        name: org.name,
        slug: org.slug,
        inserted_at: org.inserted_at
      },
      members: serialize_members(memberships, scope.user),
      can_manage_members: can_manage_members?(scope),
      mcp_sessions: serialize_mcp_sessions(scope.user),
      billing: serialize_billing(org)
    })
  end

  defp can_manage_members?(scope) do
    case Dust.Accounts.get_organization_membership(scope.user, scope.organization) do
      %{role: role} when role in [:owner, :admin] -> true
      _ -> false
    end
  end

  defp serialize_mcp_sessions(user) do
    user.id
    |> Dust.MCP.Sessions.list_active_for_user()
    |> Enum.map(fn session ->
      %{
        id: session.id,
        client_name: session.client_name,
        client_version: session.client_version,
        last_activity_at: session.last_activity_at,
        expires_at: session.expires_at
      }
    end)
  end

  defp serialize_billing(org) do
    %{
      plan: org.plan,
      configured: Dust.Billing.StripeConfig.configured?(),
      subscription: serialize_subscription(Dust.Billing.Stripe.get_subscription(org))
    }
  end

  defp serialize_subscription(nil), do: nil

  defp serialize_subscription(subscription) do
    %{
      status: subscription.status,
      plan: subscription.plan,
      interval: subscription.interval,
      current_period_end: subscription.current_period_end,
      cancel_at_period_end: subscription.cancel_at_period_end
    }
  end

  defp serialize_members(memberships, current_user) do
    Enum.map(memberships, fn m ->
      %{
        id: m.id,
        email: m.user.email,
        name: user_display_name(m.user),
        role: m.role,
        is_you: m.user.id == current_user.id,
        inserted_at: m.inserted_at
      }
    end)
  end

  defp user_display_name(user) do
    case {user.first_name, user.last_name} do
      {nil, nil} -> nil
      {first, nil} -> first
      {nil, last} -> last
      {first, last} -> "#{first} #{last}"
    end
  end
end
