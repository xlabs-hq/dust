defmodule Dust.Sync.SeqRegressionTest do
  use Dust.DataCase, async: false

  import ExUnit.CaptureLog

  alias Dust.Accounts
  alias Dust.Stores
  alias Dust.Sync
  alias Dust.Sync.StoreDB
  alias Dust.Sync.Writer

  setup do
    {:ok, user} = Accounts.create_user(%{email: "seq-regression@example.com"})

    {:ok, org} =
      Accounts.create_organization_with_owner(user, %{name: "SeqOrg", slug: "seq-regression"})

    {:ok, store} = Stores.create_store(org, %{name: "guarded"})
    %{store: store}
  end

  defp write(store_id, path, value) do
    {:ok, op} =
      Sync.write(store_id, %{
        op: :set,
        path: path,
        value: value,
        device_id: "d1",
        client_op_id: "op-#{System.unique_integer([:positive])}"
      })

    op
  end

  defp lose_data_file(store) do
    # Simulate the failure: the SQLite file vanishes (volume loss, repo
    # clean) while Postgres keeps the metadata row.
    stop_writer(store.id)
    :ok = StoreDB.delete(store.id)
  end

  defp stop_writer(store_id) do
    case Registry.lookup(Dust.Sync.WriterRegistry, store_id) do
      [{pid, _}] ->
        ref = Process.monitor(pid)
        :ok = Writer.stop(store_id)
        assert_receive {:DOWN, ^ref, :process, ^pid, _}

      [] ->
        :ok
    end
  end

  test "writes resume above the Postgres high-water mark after file loss", %{store: store} do
    for n <- 1..3, do: write(store.id, "keys/k#{n}", n)
    assert Stores.persisted_current_seq(store.id) == 3

    lose_data_file(store)

    log =
      capture_log(fn ->
        op = write(store.id, "keys/reborn", "hello")
        assert op.store_seq == 4
      end)

    assert log =~ "seq regression detected: sqlite=0 postgres=3"
    assert Sync.current_seq(store.id) == 4
  end

  test "flags an integrity alert and acknowledge clears it", %{store: store} do
    write(store.id, "keys/k1", 1)
    lose_data_file(store)

    capture_log(fn -> write(store.id, "keys/k2", 2) end)

    store = Repo.get!(Stores.Store, store.id)
    assert %DateTime{} = store.integrity_alert_at
    assert store.integrity_note =~ "seq regression"

    assert {:ok, cleared} = Stores.acknowledge_integrity_alert(store)
    assert cleared.integrity_alert_at == nil
    assert cleared.integrity_note == nil
  end

  test "the first alert is kept when the guard fires again", %{store: store} do
    write(store.id, "keys/k1", 1)
    lose_data_file(store)
    capture_log(fn -> write(store.id, "keys/k2", 2) end)

    first = Repo.get!(Stores.Store, store.id)

    lose_data_file(store)
    capture_log(fn -> write(store.id, "keys/k3", 3) end)

    second = Repo.get!(Stores.Store, store.id)
    assert second.integrity_alert_at == first.integrity_alert_at
    assert second.integrity_note == first.integrity_note
  end

  test "batch writes also respect the seq floor", %{store: store} do
    for n <- 1..3, do: write(store.id, "keys/k#{n}", n)
    lose_data_file(store)

    capture_log(fn ->
      {:ok, ops} =
        Sync.batch_write(store.id, [
          %{op: :set, path: "a", value: 1, device_id: "d1", client_op_id: "b1"},
          %{op: :set, path: "b", value: 2, device_id: "d1", client_op_id: "b2"}
        ])

      assert Enum.map(ops, & &1.store_seq) == [4, 5]
    end)
  end

  test "healthy restarts do not trip the guard", %{store: store} do
    write(store.id, "keys/k1", 1)
    stop_writer(store.id)

    write(store.id, "keys/k2", 2)

    store = Repo.get!(Stores.Store, store.id)
    assert store.integrity_alert_at == nil
    assert Sync.current_seq(store.id) == 2
  end
end
