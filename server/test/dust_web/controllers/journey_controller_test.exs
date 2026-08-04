defmodule DustWeb.JourneyControllerTest do
  # async: false — entering a journey provisions real per-store SQLite files.
  use DustWeb.ConnCase, async: false

  alias Dust.Journeys.Fixtures
  alias Dust.Journeys.Registry

  describe "the cockpit" do
    test "lists every journey, persona, and fixture", %{conn: conn} do
      conn = get(conn, ~p"/dev/journeys")
      html = html_response(conn, 200)

      assert html =~ ~s(id="journey-cockpit")

      for journey <- Registry.journeys() do
        assert html =~ journey.task
      end

      for step <- Registry.steps() do
        assert html =~ step.entry_path
      end
    end
  end

  describe "the manifest" do
    test "is machine-readable and complete", %{conn: conn} do
      manifest = conn |> get(~p"/dev/journeys/manifest.json") |> json_response(200)

      assert length(manifest["journeys"]) == length(Registry.journeys())
      assert length(manifest["personas"]) == length(Registry.personas())
      assert length(manifest["recipes"]) == length(Registry.recipes())
      assert length(manifest["fixtures"]) == length(Fixtures.all())

      step =
        manifest["journeys"]
        |> Enum.flat_map(& &1["steps"])
        |> List.first()

      # The contract the CLI and cockpit are generated from.
      for key <- ~w(id key persona outcome path ready entry_path) do
        assert Map.has_key?(step, key), "manifest step is missing #{key}"
      end
    end

    test "every step's ready landmark and entry path are declared", %{conn: conn} do
      manifest = conn |> get(~p"/dev/journeys/manifest.json") |> json_response(200)

      for journey <- manifest["journeys"], step <- journey["steps"] do
        assert step["ready"] =~ ~r/^#/, "#{step["id"]} has no landmark selector"
        assert step["entry_path"] == "/dev/journeys/enter/#{journey["key"]}/#{step["key"]}"
      end
    end
  end

  describe "entering a journey step" do
    test "signs the customer in and lands them on the real page", %{conn: conn} do
      conn = get(conn, ~p"/dev/journeys/enter/join/first_dashboard")

      assert redirected_to(conn) == "/journey-nimbus"
      assert get_session(conn, :user_token)
    end

    test "the session is genuine — the destination renders as the customer", %{conn: conn} do
      conn = get(conn, ~p"/dev/journeys/enter/join/first_dashboard")
      path = redirected_to(conn)

      # Follow the redirect with the session the entry route created. If the
      # session were fake, require_authenticated_user would bounce us to login.
      conn = get(recycle(conn), path)
      assert html_response(conn, 200)
    end

    test "resolves org and store placeholders from the provisioned persona", %{conn: conn} do
      conn = get(conn, ~p"/dev/journeys/enter/understand/audit_log")
      assert redirected_to(conn) == "/journey-acme/stores/telemetry/log"

      conn = get(recycle(conn), ~p"/dev/journeys/enter/deliver/recover_webhook")
      assert redirected_to(conn) == "/journey-beacon/stores/orders/webhooks"
    end

    test "the visitor arrives signed out", %{conn: conn} do
      conn = get(conn, ~p"/dev/journeys/enter/evaluate/landing")

      assert redirected_to(conn) == "/"
      refute get_session(conn, :user_token)
    end

    test "an unknown step is a 404, not a crash", %{conn: conn} do
      conn = get(conn, ~p"/dev/journeys/enter/nope/nothing")
      assert response(conn, 404) =~ "Unknown journey step"
    end

    test "every declared step redirects somewhere real", %{conn: conn} do
      for step <- Registry.steps() do
        conn = get(recycle(conn), step.entry_path)

        assert conn.status in [302, 303],
               "#{step.id} did not redirect (got #{conn.status})"

        destination = redirected_to(conn)
        refute destination =~ "{", "#{step.id} left an unresolved placeholder: #{destination}"
      end
    end
  end

  describe "visual fixtures" do
    test "every fixture renders its real component with no session", %{conn: conn} do
      for fixture <- Fixtures.all() do
        conn = get(recycle(conn), ~p"/dev/journeys/fixtures/#{fixture.name}")

        assert html_response(conn, 200) =~ fixture.component,
               "fixture #{fixture.name} did not render #{fixture.component}"
      end
    end

    test "an unknown fixture is a 404", %{conn: conn} do
      conn = get(conn, ~p"/dev/journeys/fixtures/nope")
      assert response(conn, 404) =~ "Unknown fixture"
    end
  end
end
