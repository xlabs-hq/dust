defmodule Dust.Accounts.MembershipManagementTest do
  use Dust.DataCase, async: true

  alias Dust.Accounts

  setup do
    {:ok, owner} = Accounts.create_user(%{email: "owner@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(owner, %{name: "Team", slug: "members-org"})

    {:ok, other} = Accounts.create_user(%{email: "member@example.com"})
    {:ok, membership} = Accounts.ensure_membership(other, org, :member)

    %{org: org, owner: owner, other: other, membership: membership}
  end

  test "roles can be changed", %{org: org, membership: membership} do
    {:ok, membership} = Accounts.get_membership_in_org(org, membership.id)
    assert {:ok, updated} = Accounts.update_member_role(membership, "admin")
    assert updated.role == :admin
  end

  test "the last owner cannot be demoted", %{org: org, owner: owner} do
    owner_membership = Accounts.get_organization_membership(owner, org)
    assert {:error, :last_owner} = Accounts.update_member_role(owner_membership, "member")
  end

  test "the last owner cannot be removed", %{org: org, owner: owner} do
    owner_membership = Accounts.get_organization_membership(owner, org)
    assert {:error, :last_owner} = Accounts.remove_member(owner_membership)
  end

  test "an owner can be demoted when another owner exists", %{
    org: org,
    owner: owner,
    membership: membership
  } do
    {:ok, _} = Accounts.update_member_role(membership, "owner")
    owner_membership = Accounts.get_organization_membership(owner, org)

    assert {:ok, updated} = Accounts.update_member_role(owner_membership, "member")
    assert updated.role == :member
  end

  test "removed members disappear from the member list", %{org: org, membership: membership} do
    assert {:ok, _} = Accounts.remove_member(membership)

    emails = org |> Accounts.list_organization_members() |> Enum.map(& &1.user.email)
    refute "member@example.com" in emails

    assert {:error, :not_found} = Accounts.get_membership_in_org(org, membership.id)
  end
end
