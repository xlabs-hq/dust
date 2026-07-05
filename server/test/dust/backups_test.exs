defmodule Dust.BackupsTest do
  # async: false — configures Dust.Backups via global application env.
  use Dust.DataCase, async: false

  alias Dust.Accounts
  alias Dust.Backups
  alias Dust.Stores
  alias Dust.Sync

  setup do
    bypass = Bypass.open()
    original = Application.get_env(:dust, Dust.Backups)

    Application.put_env(:dust, Dust.Backups,
      endpoint: "http://localhost:#{bypass.port}",
      region: "test1",
      access_key_id: "ak_test",
      secret_access_key: "sk_test",
      keep: 2
    )

    on_exit(fn ->
      case original do
        nil -> Application.delete_env(:dust, Dust.Backups)
        value -> Application.put_env(:dust, Dust.Backups, value)
      end
    end)

    {:ok, user} = Accounts.create_user(%{email: "backups@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "Backups", slug: "backups-org"})

    {:ok, store} = Stores.create_store(org, %{name: "precious"})

    {:ok, _} =
      Sync.write(store.id, %{
        op: :set,
        path: "posts/title",
        value: "keep me safe",
        device_id: "d1",
        client_op_id: "b1"
      })

    store = Repo.get!(Stores.Store, store.id) |> Repo.preload(:organization)

    %{bypass: bypass, store: store}
  end

  defp stub_storage(bypass, test_pid, list_xml) do
    Bypass.expect(bypass, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:storage, conn.method, conn.request_path, body})

      case conn.method do
        "PUT" -> Plug.Conn.resp(conn, 200, "")
        "GET" -> Plug.Conn.resp(conn, 200, list_xml)
        "DELETE" -> Plug.Conn.resp(conn, 204, "")
      end
    end)
  end

  defp list_xml(keys) do
    entries = Enum.map_join(keys, "", fn key -> "<Contents><Key>#{key}</Key></Contents>" end)
    "<?xml version=\"1.0\"?><ListBucketResult>#{entries}</ListBucketResult>"
  end

  test "uploads a working gzipped SQLite snapshot", %{bypass: bypass, store: store} do
    stub_storage(bypass, self(), list_xml([]))

    assert {:ok, key} = Backups.backup_store(store)
    assert key =~ "stores/backups-org/precious/"
    assert String.ends_with?(key, ".db.gz")

    assert_receive {:storage, "PUT", "/" <> ^key, body}

    # The uploaded object must be a functional database snapshot.
    tmp = Path.join(System.tmp_dir!(), "restore-test-#{System.unique_integer([:positive])}.db")
    File.write!(tmp, :zlib.gunzip(body))
    {:ok, conn} = Exqlite.Sqlite3.open(tmp)
    {:ok, stmt} = Exqlite.Sqlite3.prepare(conn, "SELECT value FROM store_entries")
    assert {:row, [value]} = Exqlite.Sqlite3.step(conn, stmt)
    assert value =~ "keep me safe"
    :ok = Exqlite.Sqlite3.release(conn, stmt)
    :ok = Exqlite.Sqlite3.close(conn)
    File.rm!(tmp)

    store = Repo.get!(Stores.Store, store.id)
    assert store.last_backup_seq == 1
    assert %DateTime{} = store.last_backup_at
  end

  test "prunes objects beyond the retention count", %{bypass: bypass, store: store} do
    prefix = "stores/backups-org/precious"

    old_keys = for n <- 1..4, do: "#{prefix}/2026070100000#{n}.db.gz"
    stub_storage(bypass, self(), list_xml(old_keys))

    assert {:ok, _key} = Backups.backup_store(store)

    # keep: 2 — newest two survive, the two oldest are deleted.
    assert_receive {:storage, "DELETE", "/" <> deleted_a, _}
    assert_receive {:storage, "DELETE", "/" <> deleted_b, _}
    assert Enum.sort([deleted_a, deleted_b]) == Enum.take(old_keys, 2)
  end

  test "run backs up changed stores and then goes quiet", %{bypass: bypass, store: store} do
    stub_storage(bypass, self(), list_xml([]))

    assert {:ok, %{backed_up: backed_up, failed: 0}} = Backups.run()
    assert backed_up >= 1
    assert_receive {:storage, "PUT", _, _}

    # Second run: this store's seq hasn't advanced, so no requests happen.
    # With the endpoint down, any attempted request would surface as a
    # failure in the summary.
    Bypass.down(bypass)

    assert {:ok, %{backed_up: 0, failed: 0}} = Backups.run()
    _ = store
  end

  test "configured?/0 is false without settings" do
    Application.delete_env(:dust, Dust.Backups)
    refute Backups.configured?()
  end
end
