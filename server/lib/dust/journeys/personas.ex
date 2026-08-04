defmodule Dust.Journeys.Personas do
  @moduledoc """
  Provisions the reserved customer states that journeys are entered as.

  A persona is a *real* user, with a real organization, real stores, real ops
  in real SQLite files, and real webhook history. Nothing here is a display
  fixture — once the customer is dropped into the app, every page they see is
  the production page reading the production database.

  ## Safety

  Personas own a reserved slice of the dev database and nothing else:

    * their email always ends in `@journeys.dustlayer.test`
    * their org slug always starts with `journey-`

  `reset/1` refuses to touch anything outside that slice: it asserts on both
  markers before issuing a single delete, and every delete is keyed by the
  persona's own user id or org id. An ordinary dev user with real work in the
  same database is never at risk.

  Provisioning is idempotent and resets the persona's owned records first, so
  entering a step always lands in the same state no matter what the previous
  visit did to it.
  """

  import Ecto.Query

  alias Dust.AccessTokens
  alias Dust.AccessTokens.Token
  alias Dust.Accounts
  alias Dust.Accounts.Organization
  alias Dust.Accounts.OrganizationMembership
  alias Dust.Accounts.User
  alias Dust.MCP.Session
  alias Dust.MCP.Sessions
  alias Dust.Repo
  alias Dust.Stores
  alias Dust.Stores.Store
  alias Dust.Sync
  alias Dust.Webhooks

  @email_domain "journeys.dustlayer.test"
  @org_prefix "journey-"

  # The device that seeded state appears to have come from, so the audit log
  # and device lists read like someone's laptop was here, not like a fixture.
  @seed_device "journey-seed-device"

  @specs %{
    "visitor" => %{key: "visitor", authenticated?: false},
    "new" => %{
      key: "new",
      authenticated?: true,
      email: "new@#{@email_domain}",
      first_name: "Nina",
      last_name: "Newman",
      org_slug: "#{@org_prefix}nimbus",
      org_name: "Nimbus Labs",
      plan: "free"
    },
    "returning" => %{
      key: "returning",
      authenticated?: true,
      email: "returning@#{@email_domain}",
      first_name: "Riley",
      last_name: "Journey",
      org_slug: "#{@org_prefix}acme",
      org_name: "Acme Robotics",
      plan: "pro"
    },
    "recovering" => %{
      key: "recovering",
      authenticated?: true,
      email: "recovering@#{@email_domain}",
      first_name: "Remy",
      last_name: "Beacon",
      org_slug: "#{@org_prefix}beacon",
      org_name: "Beacon Health",
      plan: "free"
    }
  }

  @teammate_email "teammate@#{@email_domain}"

  @doc """
  Bring a persona into its declared state and return the context needed to
  build a destination path.

  Returns `{:ok, context}` where context is a map with `:persona`, and for
  authenticated personas `:user`, `:org`, `:org_slug` and `:store` (the store
  that journey steps for this persona point at).
  """
  def provision("visitor"), do: {:ok, %{persona: "visitor"}}

  def provision(key) when is_map_key(@specs, key) do
    spec = Map.fetch!(@specs, key)

    user = ensure_user(spec)
    org = ensure_org(user, spec)

    reset(user, org)
    seed(key, user, org)

    {:ok,
     %{
       persona: key,
       user: user,
       org: org,
       org_slug: org.slug,
       store: primary_store(key)
     }}
  end

  def provision(_unknown), do: :error

  @doc "The store a persona's journey steps point at, if any."
  def primary_store("returning"), do: "telemetry"
  def primary_store("recovering"), do: "orders"
  def primary_store(_), do: nil

  def spec(key), do: Map.get(@specs, key)

  def reserved_email?(email) when is_binary(email),
    do: String.ends_with?(email, "@" <> @email_domain)

  def reserved_email?(_), do: false

  def reserved_org?(slug) when is_binary(slug), do: String.starts_with?(slug, @org_prefix)
  def reserved_org?(_), do: false

  # --- Provisioning ---

  defp ensure_user(spec) do
    case Accounts.get_user_by_email(spec.email) do
      %User{} = user ->
        user

      nil ->
        {:ok, user} =
          Accounts.create_user(%{
            email: spec.email,
            first_name: spec.first_name,
            last_name: spec.last_name
          })

        user
    end
  end

  defp ensure_org(user, spec) do
    org =
      case Repo.get_by(Organization, slug: spec.org_slug) do
        %Organization{} = org ->
          org

        nil ->
          {:ok, org} =
            Accounts.create_organization_with_owner(user, %{
              name: spec.org_name,
              slug: spec.org_slug
            })

          org
      end

    {:ok, org} = Accounts.update_organization_plan(org, spec.plan)
    org
  end

  # --- Reset (reserved identities only) ---

  @doc """
  Delete everything a persona owns, so the next entry starts from a known
  state. Refuses outright to run against a user or org that is not reserved.
  """
  def reset(%User{} = user, %Organization{} = org) do
    unless reserved_email?(user.email) and reserved_org?(org.slug) do
      raise ArgumentError,
            "refusing to reset non-journey identity (user #{inspect(user.email)}, " <>
              "org #{inspect(org.slug)}). Journey personas must use an " <>
              "@#{@email_domain} email and a #{@org_prefix}* org slug."
    end

    delete_stores(org)

    Repo.delete_all(from t in Token, where: t.organization_id == ^org.id)
    Repo.delete_all(from s in Session, where: s.user_id == ^user.id)

    Repo.delete_all(
      from m in OrganizationMembership,
        where: m.organization_id == ^org.id and m.user_id != ^user.id
    )

    :ok
  end

  defp delete_stores(org) do
    from(s in Store, where: s.organization_id == ^org.id)
    |> Repo.all()
    |> Enum.each(fn store -> Stores.delete_store(store, org) end)
  end

  # --- Seeding ---

  defp seed("new", _user, _org), do: :ok

  defp seed("returning", user, org) do
    {:ok, telemetry} = Stores.create_store(org, %{name: "telemetry"})
    {:ok, _sessions} = Stores.create_store(org, %{name: "sessions"})
    {:ok, _cache} = Stores.create_store(org, %{name: "cache"})

    Stores.ensure_device(@seed_device, user.id)
    Stores.rename_device(@seed_device, "Riley's laptop")

    write_entries(telemetry.id, [
      {"robots/r2-d2", %{"name" => "R2-D2", "status" => "charging", "battery" => 41}},
      {"robots/c-3po", %{"name" => "C-3PO", "status" => "active", "battery" => 88}},
      {"robots/bb-8", %{"name" => "BB-8", "status" => "active", "battery" => 67}},
      {"fleet/summary", %{"online" => 2, "charging" => 1, "region" => "eu-west"}},
      {"fleet/last_sweep", "2026-07-01T09:30:00Z"}
    ])

    # A healthy endpoint with deliveries that actually landed.
    {:ok, webhook} =
      Webhooks.create_webhook(telemetry, %{url: "https://hooks.#{@email_domain}/fleet"})

    Enum.each(1..5, fn seq ->
      Webhooks.record_delivery(webhook.id, %{
        store_seq: seq,
        status_code: 200,
        response_ms: 40 + seq * 3,
        error: nil
      })

      Webhooks.mark_delivered(webhook.id, seq)
    end)

    {:ok, _token} =
      AccessTokens.create_token(org, %{
        name: "ci-pipeline",
        scopes: ["stores:read", "entries:read", "entries:write"],
        store_access_mode: :all,
        created_by_id: user.id
      })

    add_teammate(org)
    connect_mcp_client(user)

    :ok
  end

  defp seed("recovering", user, org) do
    {:ok, orders} = Stores.create_store(org, %{name: "orders"})

    Stores.ensure_device(@seed_device, user.id)

    write_entries(orders.id, [
      {"orders/1001", %{"customer" => "Ines Okafor", "total_cents" => 4200, "state" => "paid"}},
      {"orders/1002", %{"customer" => "Tom Ridley", "total_cents" => 15_900, "state" => "paid"}},
      {"orders/1003", %{"customer" => "Dana Vu", "total_cents" => 2350, "state" => "pending"}}
    ])

    # The endpoint went down. Five failures in a row switched delivery off —
    # this is the moment the customer has to notice and recover from.
    {:ok, webhook} =
      Webhooks.create_webhook(orders, %{url: "https://hooks.#{@email_domain}/orders"})

    Enum.each(1..5, fn seq ->
      Webhooks.record_delivery(webhook.id, %{
        store_seq: seq,
        status_code: 502,
        response_ms: 30_000,
        error: "connect_timeout"
      })

      Webhooks.mark_failed(webhook.id)
    end)

    :ok
  end

  defp write_entries(store_id, entries) do
    entries
    |> Enum.with_index(1)
    |> Enum.each(fn {{path, value}, index} ->
      {:ok, _op} =
        Sync.write(store_id, %{
          op: :set,
          path: path,
          value: value,
          device_id: @seed_device,
          client_op_id: "journey-seed-#{index}"
        })
    end)
  end

  defp add_teammate(org) do
    teammate =
      case Accounts.get_user_by_email(@teammate_email) do
        %User{} = user ->
          user

        nil ->
          {:ok, user} =
            Accounts.create_user(%{
              email: @teammate_email,
              first_name: "Sam",
              last_name: "Teammate"
            })

          user
      end

    {:ok, _membership} = Accounts.ensure_membership(teammate, org, :member)
    :ok
  end

  # Claude Desktop, connected. Written straight to the bearer phase: the PKCE
  # exchange needs a code verifier we have no way to supply from a seed.
  defp connect_mcp_client(user) do
    now = DateTime.utc_now()

    %Session{}
    |> Session.changeset(%{
      session_id: "mcp_" <> Ecto.UUID.generate(),
      access_token_hash: Sessions.hash_token("journey-mcp-" <> Ecto.UUID.generate()),
      user_id: user.id,
      client_id: "claude-desktop",
      client_name: "Claude Desktop",
      client_version: "1.4",
      user_agent: "Claude Desktop/1.4",
      remote_ip: "127.0.0.1",
      expires_at: DateTime.add(now, 30 * 24 * 3600, :second),
      last_activity_at: DateTime.add(now, -3600, :second)
    })
    |> Repo.insert()
  end
end
