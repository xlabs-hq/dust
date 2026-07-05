defmodule Dust.DataCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's data layer.

  You may define functions here to be used as helpers in
  your tests.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use Dust.DataCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias Dust.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Dust.DataCase
    end
  end

  setup tags do
    Dust.DataCase.setup_sandbox(tags)

    # Clean up SQLite store files between tests. Production code keys store
    # files by `{org_slug}/{store_name}.db`, so successive tests that reuse
    # the same slug/name (the common fixture pattern) would otherwise see
    # stale data. Store-creating tests MUST be `async: false`; async tests
    # therefore never touch the dir — and must not run this cleanup, since
    # an async test's on_exit rm_rf can still be executing when the first
    # sync test starts creating stores, yanking files out from under
    # SQLite ("disk I/O error", "no such table").
    unless tags[:async] do
      store_dir = Application.get_env(:dust, :store_data_dir, "priv/stores")
      File.rm_rf!(store_dir)
      on_exit(fn -> File.rm_rf!(store_dir) end)
    end

    :ok
  end

  @doc """
  Sets up the sandbox based on the test tags.
  """
  def setup_sandbox(tags) do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(Dust.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  end

  @doc """
  A helper that transforms changeset errors into a map of messages.

      assert {:error, changeset} = Accounts.create_user(%{password: "short"})
      assert "password is too short" in errors_on(changeset).password
      assert %{password: ["password is too short"]} = errors_on(changeset)

  """
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
