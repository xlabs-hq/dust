defmodule Dust.Journeys.RegistryTest do
  use ExUnit.Case, async: true

  alias Dust.Journeys.Fixtures
  alias Dust.Journeys.Personas
  alias Dust.Journeys.Registry

  @pages_dir Path.expand("../../../assets/js/pages", __DIR__)

  describe "the registry is internally consistent" do
    test "every step names a persona that exists" do
      known = Registry.persona_keys() |> MapSet.new()

      for step <- Registry.steps() do
        assert MapSet.member?(known, step.persona),
               "#{step.id} names unknown persona #{inspect(step.persona)}"
      end
    end

    test "every recipe points at a real step of its journey" do
      for recipe <- Registry.recipes() do
        assert {:ok, _step} = Registry.fetch_step(recipe.journey, recipe.entry_step)
      end
    end

    test "step ids are unique" do
      ids = Enum.map(Registry.steps(), & &1.id)
      assert ids == Enum.uniq(ids)
    end

    test "a step whose path needs a store belongs to a persona that has one" do
      for step <- Registry.steps(), String.contains?(step.path, "{store}") do
        assert Personas.primary_store(step.persona),
               "#{step.id} needs a {store} but persona #{step.persona} has none"
      end
    end
  end

  # The landmarks are a contract between the registry and the React pages. If
  # someone renames or drops an id, these fail here — in milliseconds — instead
  # of surfacing as a mysterious timeout in `bin/journey verify` later.
  describe "landmarks exist in the pages they point at" do
    test "every step's ready selector is a real id in the frontend" do
      source = page_source()

      for step <- Registry.steps() do
        id = selector_to_id(step.ready)

        assert String.contains?(source, ~s(id="#{id}")),
               "#{step.id} waits for #{step.ready}, but no page renders id=\"#{id}\""
      end
    end

    test "every fixture's ready selector is a real id in the frontend" do
      source = page_source()

      for fixture <- Fixtures.all() do
        id = selector_to_id(fixture.ready)

        assert String.contains?(source, ~s(id="#{id}")),
               "fixture #{fixture.name} waits for #{fixture.ready}, but no page renders id=\"#{id}\""
      end
    end

    test "every recipe action's selector is a real id in the frontend" do
      source = page_source()

      for recipe <- Registry.recipes(), action <- recipe.actions do
        id = selector_to_id(action.selector)

        assert String.contains?(source, ~s(id="#{id}")),
               "recipe #{recipe.key} acts on #{action.selector}, but no page renders id=\"#{id}\""
      end
    end
  end

  defp selector_to_id("#" <> id), do: id

  defp page_source do
    @pages_dir
    |> Path.join("**/*.tsx")
    |> Path.wildcard()
    |> Enum.map_join("\n", &File.read!/1)
  end
end
