defmodule DustWeb.Api.RollbackControllerTest do
  use DustWeb.ConnCase, async: false

  alias Dust.Accounts
  alias Dust.Stores
  alias Dust.Sync

  setup do
    {:ok, user} = Accounts.create_user(%{email: "rollback-api@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "Rollback", slug: "rollbackorg"})

    {:ok, store} = Stores.create_store(org, %{name: "history"})

    {:ok, token} =
      Stores.create_store_token(store, %{
        name: "rb-tok",
        read: true,
        write: true,
        created_by_id: user.id
      })

    write = fn path, value, op_id ->
      {:ok, _} =
        Sync.write(store.id, %{
          op: :set,
          path: path,
          value: value,
          device_id: "d",
          client_op_id: op_id
        })
    end

    # seq 1..3: title v1, status draft, then title v2
    write.("posts/title", "v1", "o1")
    write.("posts/status", "draft", "o2")
    write.("posts/title", "v2", "o3")

    %{org: org, store: store, token: token}
  end

  defp api_conn(conn, token) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer #{token.raw_token}")
  end

  test "rolls the whole store back to a seq", %{conn: conn, store: store, token: token} do
    resp =
      conn
      |> api_conn(token)
      |> post("/api/stores/rollbackorg/history/rollback", %{to_seq: 2})

    body = json_response(resp, 200)
    assert body["ok"] == true
    assert body["ops_written"] == 1

    assert Sync.get_entry(store.id, "posts/title").value == "v1"
    assert Sync.get_entry(store.id, "posts/status").value == "draft"
  end

  test "rolls a single path back", %{conn: conn, store: store, token: token} do
    resp =
      conn
      |> api_conn(token)
      |> post("/api/stores/rollbackorg/history/rollback", %{to_seq: 1, path: "posts/title"})

    assert json_response(resp, 200)["ops_written"] == 1
    assert Sync.get_entry(store.id, "posts/title").value == "v1"
    # Other paths untouched by a path rollback.
    assert Sync.get_entry(store.id, "posts/status").value == "draft"
  end

  test "no-op rollback reports zero ops", %{conn: conn, token: token} do
    resp =
      conn
      |> api_conn(token)
      |> post("/api/stores/rollbackorg/history/rollback", %{to_seq: 3, path: "posts/title"})

    assert json_response(resp, 200)["ops_written"] == 0
  end

  test "read-only tokens are rejected", %{conn: conn, store: store} do
    {:ok, ro_user} = Accounts.create_user(%{email: "rollback-ro@example.com"})

    {:ok, ro_token} =
      Stores.create_store_token(store, %{name: "ro", read: true, created_by_id: ro_user.id})

    resp =
      conn
      |> api_conn(ro_token)
      |> post("/api/stores/rollbackorg/history/rollback", %{to_seq: 1})

    assert resp.status == 403
  end

  test "missing to_seq is a 400", %{conn: conn, token: token} do
    resp =
      conn
      |> api_conn(token)
      |> post("/api/stores/rollbackorg/history/rollback", %{})

    assert resp.status == 400
  end
end
