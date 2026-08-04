defmodule DustWeb.JourneyController do
  @moduledoc """
  Development-only doorways into the customer journey.

  These routes are compiled only in dev and test (see the `Mix.env()` gate in
  `DustWeb.Router`) — a production build does not contain them. They exist to
  make the customer's experience reachable in one click, for designers,
  engineers, and automated agents alike.

  Nothing here weakens the application. `enter/2` provisions a reserved persona
  and creates an ordinary session the same way the WorkOS callback does, then
  redirects into the normal authenticated route. From that moment the customer
  is inside the real app: real session, real CSRF, real controllers, real
  database. The bypass is only the doorway.
  """

  use DustWeb, :controller

  alias Dust.Accounts
  alias Dust.Journeys.Fixtures
  alias Dust.Journeys.Personas
  alias Dust.Journeys.Registry

  @doc "The visual journey cockpit."
  def index(conn, _params) do
    conn
    |> put_root_layout(false)
    |> put_layout(false)
    |> put_view(DustWeb.JourneyHTML)
    |> render(:cockpit,
      journeys: Registry.journeys(),
      personas: Registry.personas(),
      recipes: Registry.recipes(),
      fixtures: Fixtures.all()
    )
  end

  @doc "The machine-readable registry. The cockpit and `bin/journey` read this."
  def manifest(conn, _params) do
    json(conn, Registry.manifest())
  end

  @doc """
  Enter a journey step as its persona.

  Provisions the persona (resetting only its own records), logs it in, and
  redirects to the real customer destination.
  """
  def enter(conn, %{"journey" => journey_key, "step" => step_key}) do
    with {:ok, step} <- Registry.fetch_step(journey_key, step_key),
         {:ok, context} <- Personas.provision(step.persona) do
      conn
      |> start_session(context)
      |> redirect(to: Registry.resolve_path(step.path, context))
    else
      :error ->
        conn
        |> put_status(:not_found)
        |> text("Unknown journey step: #{journey_key}.#{step_key}")
    end
  end

  @doc """
  Render a real page component with deterministic props — no database, no
  session. For layout, typography, and state-variant work.
  """
  def fixture(conn, %{"name" => name}) do
    case Fixtures.fetch(name) do
      {:ok, fixture} ->
        conn
        |> assign_shared_props(fixture.shared)
        |> render_inertia(fixture.component, fixture.props)

      :error ->
        conn
        |> put_status(:not_found)
        |> text("Unknown fixture: #{name}")
    end
  end

  # A session created exactly as the real login creates one: a genuine
  # session token, so every downstream plug behaves as it does in production.
  defp start_session(conn, %{user: user}) do
    token = Accounts.generate_user_session_token(user)

    conn
    |> configure_session(renew: true)
    |> clear_session()
    |> put_session(:user_token, token)
  end

  # The curious visitor is genuinely signed out.
  defp start_session(conn, _visitor) do
    conn
    |> configure_session(renew: true)
    |> clear_session()
  end

  # Fixture props stand in for what InertiaShare assigns from the session.
  defp assign_shared_props(conn, shared) do
    Enum.reduce(shared, conn, fn {key, value}, conn ->
      assign_prop(conn, key, value)
    end)
  end
end
