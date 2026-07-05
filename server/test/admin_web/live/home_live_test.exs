defmodule AdminWeb.HomeLiveTest do
  use AdminWeb.ConnCase, async: true

  import Dust.AccountsFixtures

  test "renders the overview with key stats", %{conn: conn} do
    organization_fixture(%{slug: "home-org"})

    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Overview"
    assert html =~ "Organizations"
    assert html =~ "MRR"
    assert html =~ "home-org"
  end

  test "links to the Oban dashboard", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert view |> element("a", "Jobs") |> render() =~ "/oban"
  end
end
