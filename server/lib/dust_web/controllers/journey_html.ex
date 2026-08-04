defmodule DustWeb.JourneyHTML do
  @moduledoc """
  The journey cockpit. Deliberately self-contained: it carries its own styles
  rather than riding the Inertia/Vite bundle, so it renders identically whether
  or not the asset watcher is running.
  """

  use DustWeb, :html

  embed_templates "journey_html/*"

  @doc "Persona colour, so a persona is recognisable at a glance across the page."
  def persona_tint("visitor"), do: "visitor"
  def persona_tint("new"), do: "new"
  def persona_tint("returning"), do: "returning"
  def persona_tint("recovering"), do: "recovering"
  def persona_tint(_), do: "visitor"
end
