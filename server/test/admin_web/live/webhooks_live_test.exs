defmodule AdminWeb.WebhooksLiveTest do
  # async: false — creates stores, whose SQLite files live in a shared
  # on-disk data dir.
  use AdminWeb.ConnCase, async: false

  import Dust.AccountsFixtures

  alias Dust.Repo
  alias Dust.Stores
  alias Dust.Webhooks
  alias Dust.Webhooks.Webhook

  setup do
    org = organization_fixture(%{slug: "admin-hooks"})
    {:ok, store} = Stores.create_store(org, %{name: "hooked"})
    %{org: org, store: store}
  end

  test "lists endpoints with failing ones first", %{conn: conn, store: store} do
    {:ok, _ok} = Webhooks.create_webhook(store, %{url: "https://fine.example/hook"})
    {:ok, broken} = Webhooks.create_webhook(store, %{url: "https://broken.example/hook"})

    {:ok, _} =
      broken
      |> Ecto.Changeset.change(active: false, failure_count: 12)
      |> Repo.update()

    {:ok, _view, html} = live(conn, ~p"/webhooks")

    assert html =~ "broken.example"
    assert html =~ "fine.example"
    assert html =~ "disabled"

    # Failing endpoint sorts above the healthy one.
    {broken_pos, _} = :binary.match(html, "broken.example")
    {fine_pos, _} = :binary.match(html, "fine.example")
    assert broken_pos < fine_pos
  end

  test "re-enable resets the endpoint", %{conn: conn, store: store} do
    {:ok, webhook} = Webhooks.create_webhook(store, %{url: "https://broken.example/hook"})

    {:ok, _} =
      webhook
      |> Ecto.Changeset.change(active: false, failure_count: 3)
      |> Repo.update()

    {:ok, view, _html} = live(conn, ~p"/webhooks")

    view
    |> element("button[phx-value-id='#{webhook.id}']", "Re-enable")
    |> render_click()

    reloaded = Repo.get!(Webhook, webhook.id)
    assert reloaded.active
    assert reloaded.failure_count == 0
  end
end
