defmodule Dust.Journeys.Registry do
  @moduledoc """
  The single machine-readable definition of Dust's customer journeys.

  Every journey step is declared exactly once, here. The dev cockpit, the
  `bin/journey` CLI, and the JSON manifest are all generated from this module,
  so the documentation, the automation, and the dev UI cannot drift apart.

  A journey describes *why* a customer is here (a task in their language), not
  which routes exist. Each step names the moment, the persona living it, the
  outcome the customer should reach, and the DOM landmark that proves the page
  arrived.

  Destination paths are templates. `{org}` and `{store}` are filled in at entry
  time from the provisioned persona (see `Dust.Journeys.Personas`), because a
  persona's org slug and store names are only real once they exist in the
  database.
  """

  @personas [
    %{
      key: "visitor",
      label: "Curious visitor",
      description: "Not signed in. Deciding whether Dust is for them."
    },
    %{
      key: "new",
      label: "New customer, empty workspace",
      description: "Signed up moments ago. No stores, no tokens, nothing to show yet."
    },
    %{
      key: "returning",
      label: "Returning customer with live work",
      description:
        "Three stores with real state and history, a healthy webhook, an API token, " <>
          "a teammate, and Claude Desktop connected over MCP."
    },
    %{
      key: "recovering",
      label: "Customer whose delivery stopped",
      description:
        "A store whose webhook failed five times and was switched off. Their work is " <>
          "piling up undelivered and they need to notice and recover."
    }
  ]

  @journeys [
    %{
      key: "evaluate",
      task: "Decide whether this product is for me",
      steps: [
        %{
          key: "landing",
          persona: "visitor",
          outcome: "Understand what Dust does and what it costs, without signing up",
          path: "/",
          ready: "#landing-page"
        },
        %{
          key: "pricing",
          persona: "visitor",
          outcome: "See the plans and judge whether the free tier is enough to start",
          path: "/#pricing",
          ready: "#pricing"
        }
      ]
    },
    %{
      key: "join",
      task: "Create an account and get oriented",
      steps: [
        %{
          key: "register",
          persona: "visitor",
          outcome: "Start an account with an obvious next step and no surprises",
          path: "/auth/register",
          ready: "#register-page"
        },
        %{
          key: "sign_in",
          persona: "visitor",
          outcome: "Get back in, or discover the way back in if the password is gone",
          path: "/auth/login",
          ready: "#login-page"
        },
        %{
          key: "first_dashboard",
          persona: "new",
          outcome: "Land in an empty workspace that says what to do first",
          path: "/{org}",
          ready: "#dashboard-page"
        }
      ]
    },
    %{
      key: "store",
      task: "Start the primary task: keep state in a store",
      steps: [
        %{
          key: "empty_library",
          persona: "new",
          outcome: "See an empty store list that offers the first store rather than a void",
          path: "/{org}/stores",
          ready: "#stores-page"
        },
        %{
          key: "create_store",
          persona: "new",
          outcome: "Name a store and understand what naming it commits to",
          path: "/{org}/stores/new",
          ready: "#store-create-page"
        },
        %{
          key: "inspect_state",
          persona: "returning",
          outcome: "Open a store and read its actual live state, not a placeholder",
          path: "/{org}/stores/{store}",
          ready: "#store-detail-page"
        }
      ]
    },
    %{
      key: "understand",
      task: "Understand what is happening to my data",
      steps: [
        %{
          key: "activity",
          persona: "returning",
          outcome: "See recent activity and know the system is doing something",
          path: "/{org}",
          ready: "#activity-card"
        },
        %{
          key: "audit_log",
          persona: "returning",
          outcome: "Trace who changed which key, when, and from which device",
          path: "/{org}/stores/{store}/log",
          ready: "#audit-log-page"
        }
      ]
    },
    %{
      key: "deliver",
      task: "Get events out to my own systems, and recover when they stop",
      steps: [
        %{
          key: "healthy_webhook",
          persona: "returning",
          outcome: "Confirm the endpoint is subscribed and deliveries are landing",
          path: "/{org}/stores/{store}/webhooks",
          ready: "#webhooks-page"
        },
        %{
          key: "recover_webhook",
          persona: "recovering",
          outcome:
            "Notice delivery is switched off, understand why, and get it running again " <>
              "without losing the backlog",
          path: "/{org}/stores/{store}/webhooks",
          ready: "#reactivate-webhook"
        }
      ]
    },
    %{
      key: "automate",
      task: "Connect automated tools",
      steps: [
        %{
          key: "tokens",
          persona: "returning",
          outcome: "See which credentials exist and what each one can reach",
          path: "/{org}/tokens",
          ready: "#tokens-page"
        },
        %{
          key: "mint_token",
          persona: "returning",
          outcome: "Scope a new token deliberately rather than granting everything",
          path: "/{org}/tokens/new",
          ready: "#token-create-page"
        },
        %{
          key: "mcp_clients",
          persona: "returning",
          outcome: "See which AI clients are connected and be able to cut one off",
          path: "/{org}/settings",
          ready: "#mcp-clients"
        }
      ]
    },
    %{
      key: "account",
      task: "Manage payment, people, and preferences",
      steps: [
        %{
          key: "settings",
          persona: "returning",
          outcome: "Find people, plan, and connections in one predictable place",
          path: "/{org}/settings",
          ready: "#settings-page"
        },
        %{
          key: "billing",
          persona: "returning",
          outcome: "Understand the current plan and what upgrading would cost",
          path: "/{org}/settings",
          ready: "#billing"
        },
        %{
          key: "return_visit",
          persona: "returning",
          outcome: "Come back tomorrow and pick the thread straight back up",
          path: "/{org}",
          ready: "#dashboard-page"
        }
      ]
    }
  ]

  # Level 3: action recipes. Direct entry proves a moment exists; these prove
  # the customer can actually get from one moment to the next. Executed by
  # `bin/journey verify`.
  @recipes [
    %{
      key: "create_store",
      journey: "store",
      persona: "new",
      outcome: "A named store is accepted and the customer lands on its detail page",
      entry_step: "create_store",
      actions: [
        %{action: "fill", selector: "#name", value: "launch-metrics"},
        %{action: "click", selector: "#create-store-submit"},
        %{action: "expect", selector: "#store-detail-page"}
      ]
    },
    %{
      key: "recover_webhook",
      journey: "deliver",
      persona: "recovering",
      outcome: "A switched-off webhook can be turned back on from the page that reports it",
      entry_step: "recover_webhook",
      actions: [
        %{action: "click", selector: "#reactivate-webhook"},
        %{action: "expect_gone", selector: "#reactivate-webhook"}
      ]
    }
  ]

  def personas, do: @personas

  def journeys, do: @journeys

  def recipes, do: @recipes

  def persona_keys, do: Enum.map(@personas, & &1.key)

  @doc "Every step, flattened, each tagged with its journey and entry path."
  def steps do
    for journey <- @journeys, step <- journey.steps do
      step
      |> Map.put(:journey, journey.key)
      |> Map.put(:task, journey.task)
      |> Map.put(:id, "#{journey.key}.#{step.key}")
      |> Map.put(:entry_path, "/dev/journeys/enter/#{journey.key}/#{step.key}")
    end
  end

  @doc "Look up one step by journey and step key."
  def fetch_step(journey_key, step_key) do
    case Enum.find(steps(), &(&1.journey == journey_key and &1.key == step_key)) do
      nil -> :error
      step -> {:ok, step}
    end
  end

  @doc "Look up one step by its dotted id, e.g. `store.create_store`."
  def fetch_step(id) when is_binary(id) do
    case String.split(id, ".") do
      [journey_key, step_key] -> fetch_step(journey_key, step_key)
      _ -> :error
    end
  end

  @doc """
  The machine-readable manifest. Consumed by the cockpit and by `bin/journey`;
  served at `/dev/journeys/manifest.json`.
  """
  def manifest do
    %{
      personas: @personas,
      journeys:
        Enum.map(@journeys, fn journey ->
          %{
            key: journey.key,
            task: journey.task,
            steps:
              Enum.map(journey.steps, fn step ->
                step
                |> Map.put(:id, "#{journey.key}.#{step.key}")
                |> Map.put(:entry_path, "/dev/journeys/enter/#{journey.key}/#{step.key}")
              end)
          }
        end),
      recipes:
        Enum.map(@recipes, fn recipe ->
          Map.put(
            recipe,
            :entry_path,
            "/dev/journeys/enter/#{recipe.journey}/#{recipe.entry_step}"
          )
        end),
      fixtures:
        Enum.map(Dust.Journeys.Fixtures.all(), fn fixture ->
          %{
            name: fixture.name,
            description: fixture.description,
            component: fixture.component,
            ready: fixture.ready,
            path: "/dev/journeys/fixtures/#{fixture.name}"
          }
        end)
    }
  end

  @doc """
  Fill `{org}` and `{store}` in a step's path from a provisioned persona context.
  """
  def resolve_path(path, context) do
    path
    |> String.replace("{org}", to_string(context[:org_slug] || ""))
    |> String.replace("{store}", to_string(context[:store] || ""))
  end
end
