defmodule DustWeb.WebhookPageControllerTest do
  use DustWeb.ConnCase

  alias Dust.Accounts
  alias Dust.Repo
  alias Dust.Stores
  alias Dust.Webhooks
  alias Dust.Webhooks.Webhook

  setup %{conn: conn} do
    {:ok, user} = Accounts.create_user(%{email: "hooks@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "Hooks", slug: "hooks-org"})

    {:ok, store} = Stores.create_store(org, %{name: "blog"})
    token = Accounts.generate_user_session_token(user)
    conn = init_test_session(conn, %{user_token: token})

    %{conn: conn, org: org, store: store}
  end

  test "create reveals the signing secret exactly once", %{conn: conn, org: org, store: store} do
    conn =
      post(conn, ~p"/#{org.slug}/stores/#{store.name}/webhooks", %{
        url: "https://example.com/hook"
      })

    location = redirected_to(conn)

    webhook = Repo.get_by!(Webhook, store_id: store.id)

    conn = get(conn, location)
    assert conn.resp_body =~ webhook.secret

    # A fresh request no longer carries the secret.
    conn = get(conn, location)
    refute conn.resp_body =~ webhook.secret
  end

  test "update changes the URL", %{conn: conn, org: org, store: store} do
    {:ok, webhook} = Webhooks.create_webhook(store, %{url: "https://old.example/hook"})

    conn =
      patch(conn, ~p"/#{org.slug}/stores/#{store.name}/webhooks/#{webhook.id}", %{
        url: "https://new.example/hook"
      })

    assert redirected_to(conn) =~ "/webhooks"
    assert Repo.get!(Webhook, webhook.id).url == "https://new.example/hook"
  end

  test "update rejects an invalid URL", %{conn: conn, org: org, store: store} do
    {:ok, webhook} = Webhooks.create_webhook(store, %{url: "https://old.example/hook"})

    patch(conn, ~p"/#{org.slug}/stores/#{store.name}/webhooks/#{webhook.id}", %{
      url: "not-a-url"
    })

    assert Repo.get!(Webhook, webhook.id).url == "https://old.example/hook"
  end

  test "reactivate re-enables a disabled endpoint", %{conn: conn, org: org, store: store} do
    {:ok, webhook} = Webhooks.create_webhook(store, %{url: "https://flaky.example/hook"})

    {:ok, _} =
      webhook
      |> Ecto.Changeset.change(active: false, failure_count: 7)
      |> Repo.update()

    conn =
      post(conn, ~p"/#{org.slug}/stores/#{store.name}/webhooks/#{webhook.id}/reactivate")

    assert redirected_to(conn) =~ "/webhooks"
    reloaded = Repo.get!(Webhook, webhook.id)
    assert reloaded.active
    assert reloaded.failure_count == 0
  end
end
