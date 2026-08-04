defmodule Dust.Journeys.PersonasTest do
  # async: false — personas create real per-store SQLite files.
  use Dust.DataCase, async: false

  alias Dust.Accounts
  alias Dust.Accounts.Organization
  alias Dust.Accounts.User
  alias Dust.Journeys.Personas
  alias Dust.Repo
  alias Dust.Stores
  alias Dust.Sync
  alias Dust.Webhooks

  describe "provision/1" do
    test "the visitor is nobody" do
      assert {:ok, %{persona: "visitor"} = context} = Personas.provision("visitor")
      refute Map.has_key?(context, :user)
    end

    test "the new customer gets an empty workspace" do
      assert {:ok, context} = Personas.provision("new")

      assert context.org_slug == "journey-nimbus"
      assert context.user.email == "new@journeys.dustlayer.test"
      assert context.store == nil
      assert Stores.list_stores(context.org) == []
    end

    test "the returning customer gets stores with real state, history, and a healthy webhook" do
      assert {:ok, context} = Personas.provision("returning")

      stores = Stores.list_stores(context.org)
      assert length(stores) == 3

      telemetry = Enum.find(stores, &(&1.name == "telemetry"))
      assert telemetry
      assert context.store == "telemetry"

      # Real ops in a real SQLite file — the audit log and store detail page
      # read these, not a fixture. Seeded maps are stored as leaf entries, so
      # the five seeded values land as thirteen leaves.
      entry = Sync.get_entry(telemetry.id, "robots/r2-d2")
      assert entry.value["name"] == "R2-D2"
      assert Sync.entry_count(telemetry.id) == 13

      assert [webhook] = Webhooks.list_webhooks(telemetry)
      assert webhook.active
      assert webhook.failure_count == 0
      assert length(Webhooks.list_deliveries(webhook.id)) == 5

      assert [_ci_token] = Dust.AccessTokens.list_org_tokens(context.org)
      assert length(Accounts.list_organization_members(context.org)) == 2
      assert [session] = Dust.MCP.Sessions.list_active_for_user(context.user.id)
      assert session.client_name == "Claude Desktop"
    end

    test "the recovering customer's webhook is switched off after five failures" do
      assert {:ok, context} = Personas.provision("recovering")

      [orders] = Stores.list_stores(context.org)
      assert orders.name == "orders"

      assert [webhook] = Webhooks.list_webhooks(orders)
      refute webhook.active
      assert webhook.failure_count == 5

      deliveries = Webhooks.list_deliveries(webhook.id)
      assert length(deliveries) == 5
      assert Enum.all?(deliveries, &(&1.status_code == 502))
    end

    test "entering twice lands in the same state — provisioning resets, it does not accumulate" do
      assert {:ok, first} = Personas.provision("returning")
      assert {:ok, second} = Personas.provision("returning")

      assert first.user.id == second.user.id
      assert first.org.id == second.org.id

      # Not six stores, not ten deliveries, not two Claude Desktops.
      assert length(Stores.list_stores(second.org)) == 3
      assert length(Accounts.list_organization_members(second.org)) == 2
      assert length(Dust.MCP.Sessions.list_active_for_user(second.user.id)) == 1

      telemetry = Enum.find(Stores.list_stores(second.org), &(&1.name == "telemetry"))
      assert Sync.entry_count(telemetry.id) == 13
    end

    test "unknown personas are rejected" do
      assert :error = Personas.provision("nobody")
    end
  end

  describe "reset/2 safety" do
    test "refuses a user who is not a reserved journey identity" do
      {:ok, real_user} = Accounts.create_user(%{email: "james@xlabs.io"})

      {:ok, journey_org} =
        Accounts.create_organization_with_owner(real_user, %{
          name: "Journeys",
          slug: "journey-acme"
        })

      assert_raise ArgumentError, ~r/refusing to reset non-journey identity/, fn ->
        Personas.reset(real_user, journey_org)
      end
    end

    test "refuses an org that is not a reserved journey org" do
      {:ok, persona_user} = Accounts.create_user(%{email: "returning@journeys.dustlayer.test"})

      {:ok, real_org} =
        Accounts.create_organization_with_owner(persona_user, %{name: "Acme", slug: "acme-real"})

      assert_raise ArgumentError, ~r/refusing to reset non-journey identity/, fn ->
        Personas.reset(persona_user, real_org)
      end
    end

    test "a real user's work in the same database is untouched by provisioning" do
      {:ok, real_user} = Accounts.create_user(%{email: "james@xlabs.io"})

      {:ok, real_org} =
        Accounts.create_organization_with_owner(real_user, %{
          name: "Real Work",
          slug: "real-work"
        })

      {:ok, real_store} = Stores.create_store(real_org, %{name: "production"})

      {:ok, _} = Personas.provision("returning")
      {:ok, _} = Personas.provision("recovering")

      assert Repo.get(User, real_user.id)
      assert Repo.get(Organization, real_org.id)
      assert [survivor] = Stores.list_stores(real_org)
      assert survivor.id == real_store.id
    end
  end

  describe "reserved identity markers" do
    test "recognises reserved emails and orgs" do
      assert Personas.reserved_email?("returning@journeys.dustlayer.test")
      refute Personas.reserved_email?("james@xlabs.io")
      refute Personas.reserved_email?(nil)

      assert Personas.reserved_org?("journey-acme")
      refute Personas.reserved_org?("acme")
      refute Personas.reserved_org?(nil)
    end
  end
end
