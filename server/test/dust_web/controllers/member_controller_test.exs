defmodule DustWeb.MemberControllerTest do
  use DustWeb.ConnCase

  alias Dust.Accounts

  setup %{conn: conn} do
    {:ok, owner} = Accounts.create_user(%{email: "boss@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(owner, %{name: "Crew", slug: "crew-org"})

    {:ok, member} = Accounts.create_user(%{email: "crew@example.com"})
    {:ok, membership} = Accounts.ensure_membership(member, org, :member)

    owner_conn =
      init_test_session(conn, %{user_token: Accounts.generate_user_session_token(owner)})

    member_conn =
      init_test_session(build_conn(), %{user_token: Accounts.generate_user_session_token(member)})

    %{owner_conn: owner_conn, member_conn: member_conn, org: org, membership: membership}
  end

  test "owners can change roles", %{owner_conn: conn, org: org, membership: membership} do
    conn = patch(conn, ~p"/#{org.slug}/settings/members/#{membership.id}", %{role: "admin"})
    assert redirected_to(conn) =~ "/settings"

    {:ok, reloaded} = Accounts.get_membership_in_org(org, membership.id)
    assert reloaded.role == :admin
  end

  test "owners can remove members", %{owner_conn: conn, org: org, membership: membership} do
    conn = delete(conn, ~p"/#{org.slug}/settings/members/#{membership.id}")
    assert redirected_to(conn) =~ "/settings"
    assert {:error, :not_found} = Accounts.get_membership_in_org(org, membership.id)
  end

  test "plain members cannot manage roles", %{member_conn: conn, org: org, membership: membership} do
    patch(conn, ~p"/#{org.slug}/settings/members/#{membership.id}", %{role: "owner"})

    {:ok, reloaded} = Accounts.get_membership_in_org(org, membership.id)
    assert reloaded.role == :member
  end

  test "admins cannot grant the owner role (no self-promotion)", %{org: org} do
    {:ok, admin} = Accounts.create_user(%{email: "sneaky-admin@example.com"})
    {:ok, admin_membership} = Accounts.ensure_membership(admin, org, :admin)

    conn =
      init_test_session(build_conn(), %{user_token: Accounts.generate_user_session_token(admin)})

    patch(conn, ~p"/#{org.slug}/settings/members/#{admin_membership.id}", %{role: "owner"})

    {:ok, reloaded} = Accounts.get_membership_in_org(org, admin_membership.id)
    assert reloaded.role == :admin
  end

  test "admins cannot demote or remove owners", %{org: org} do
    {:ok, admin} = Accounts.create_user(%{email: "admin2@example.com"})
    {:ok, _} = Accounts.ensure_membership(admin, org, :admin)

    # A second owner so the last-owner guard isn't what stops us.
    {:ok, owner2} = Accounts.create_user(%{email: "owner2@example.com"})
    {:ok, owner2_membership} = Accounts.ensure_membership(owner2, org, :owner)

    conn =
      init_test_session(build_conn(), %{user_token: Accounts.generate_user_session_token(admin)})

    patch(conn, ~p"/#{org.slug}/settings/members/#{owner2_membership.id}", %{role: "member"})
    {:ok, reloaded} = Accounts.get_membership_in_org(org, owner2_membership.id)
    assert reloaded.role == :owner

    delete(conn, ~p"/#{org.slug}/settings/members/#{owner2_membership.id}")
    assert {:ok, _} = Accounts.get_membership_in_org(org, owner2_membership.id)
  end
end
