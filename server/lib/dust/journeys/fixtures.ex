defmodule Dust.Journeys.Fixtures do
  @moduledoc """
  Level 1 visual fixtures.

  A catalogue of deterministic prop sets for rendering the real Inertia
  React pages via `render_inertia/3` without touching the database or
  authentication. Used to screenshot and visually iterate on pages in
  isolation.

  Every prop shape here is copied from the real controller that normally
  renders the page (and, for authenticated pages, from
  `DustWeb.Plugs.InertiaShare`) so that a fixture render is indistinguishable
  from the real thing. All values are fixed and deterministic — no
  `DateTime.utc_now/0`, no randomness — so screenshots are stable across
  runs.
  """

  alias Dust.AccessTokens

  # Shared fake identity, reused across every authenticated fixture.

  @user_id "f19a0d00-1111-4a11-8a11-000000000001"
  @org_id "f19a0d00-1111-4a11-8a11-000000000002"
  @member_other_id "f19a0d00-1111-4a11-8a11-000000000003"

  @user %{
    id: @user_id,
    email: "riley@journeys.dustlayer.test",
    name: "Riley Journey"
  }

  @organization %{
    id: @org_id,
    name: "Acme Robotics",
    slug: "journey-acme"
  }

  # Store ids reused across the stores/audit-log/webhooks fixtures so the
  # catalogue reads as one coherent organization.
  @store_prod_id "f19a0d00-2222-4a11-8a11-000000000001"
  @store_queue_id "f19a0d00-2222-4a11-8a11-000000000002"
  @store_legacy_id "f19a0d00-2222-4a11-8a11-000000000003"

  @token_ci_id "f19a0d00-3333-4a11-8a11-000000000001"
  @token_mirror_id "f19a0d00-3333-4a11-8a11-000000000002"
  @token_created_id "f19a0d00-3333-4a11-8a11-000000000099"

  @webhook_healthy_id "f19a0d00-4444-4a11-8a11-000000000001"
  @webhook_failing_id "f19a0d00-4444-4a11-8a11-000000000002"

  @mcp_session_id "f19a0d00-5555-4a11-8a11-000000000001"

  @doc "List all fixtures, in display order."
  def all, do: fixtures()

  @doc "Fetch a single fixture by its kebab-case name."
  def fetch(name) when is_binary(name) do
    case Enum.find(fixtures(), &(&1.name == name)) do
      nil -> :error
      fixture -> {:ok, fixture}
    end
  end

  def fetch(_name), do: :error

  # Shared-prop block for authenticated pages, mirroring exactly what
  # DustWeb.Plugs.InertiaShare assigns for a signed-in user with one org.
  defp shared_authenticated do
    %{
      current_user: @user,
      current_organization: @organization,
      user_organizations: [@organization],
      # Deliberately nil. A fixture has no database and no session, so there is
      # no real socket to join — `useChannel` skips connecting when the token is
      # absent. A dummy token would make the page open a websocket that fails
      # verification, filling the console with errors that aren't real defects.
      socket_token: nil,
      flash: %{info: nil, error: nil}
    }
  end

  defp fixtures do
    [
      %{
        name: "landing",
        description: "The public marketing homepage — what a visitor sees before signing up.",
        component: "Landing",
        ready: "#landing-page",
        shared: %{},
        props: %{}
      },
      %{
        name: "login",
        description: "The sign-in screen — email first, then password.",
        component: "Auth/Login",
        ready: "#login-page",
        shared: %{},
        props: %{dev_bypass: false}
      },
      %{
        name: "register",
        description: "The account creation screen.",
        component: "Auth/Register",
        ready: "#register-page",
        shared: %{},
        props: %{}
      },
      %{
        name: "dashboard-empty",
        description: "A brand-new organization's dashboard, before creating a first store.",
        component: "Dashboard/Index",
        ready: "#dashboard-page",
        shared: shared_authenticated(),
        props: %{
          stats: %{stores: 0, tokens: 0, entries: 0},
          usage: %{
            plan: "free",
            retention_days: 7,
            stores: %{used: 0, limit: 1},
            keys: %{store: nil, used: 0, limit: 1_000},
            storage: %{used: 0, limit: 100_000_000}
          },
          activity: [],
          webhooks: %{total: 0, failing: 0}
        }
      },
      %{
        name: "dashboard-active",
        description:
          "A busy organization's dashboard — usage, live activity feed, webhook health.",
        component: "Dashboard/Index",
        ready: "#dashboard-page",
        shared: shared_authenticated(),
        props: %{
          stats: %{stores: 4, tokens: 3, entries: 18_452},
          usage: %{
            plan: "pro",
            retention_days: 30,
            stores: %{used: 4, limit: nil},
            keys: %{store: "prod-config", used: 812, limit: 100_000},
            storage: %{used: 2_400_000_000, limit: 10_000_000_000}
          },
          activity: [
            %{
              store: "prod-config",
              seq: 1842,
              op: "set",
              path: "flags.checkout_v2",
              at: ~U[2026-07-12 16:42:10Z]
            },
            %{
              store: "agent-queue",
              seq: 947,
              op: "merge",
              path: "queue.next",
              at: ~U[2026-07-12 16:38:55Z]
            },
            %{
              store: "prod-config",
              seq: 1841,
              op: "delete",
              path: "flags.legacy_banner",
              at: ~U[2026-07-12 15:59:03Z]
            },
            %{
              store: "billing-cache",
              seq: 302,
              op: "set",
              path: "invoices.inv_2201.status",
              at: ~U[2026-07-12 14:20:41Z]
            },
            %{
              store: "agent-queue",
              seq: 946,
              op: "set",
              path: "queue.dispatched",
              at: ~U[2026-07-12 13:05:12Z]
            },
            %{
              store: "prod-config",
              seq: 1840,
              op: "merge",
              path: "settings.theme",
              at: ~U[2026-07-12 09:11:27Z]
            }
          ],
          webhooks: %{total: 3, failing: 1}
        }
      },
      %{
        name: "stores-empty",
        description: "The stores list before any store has been created.",
        component: "Stores/Index",
        ready: "#stores-page",
        shared: shared_authenticated(),
        props: %{stores: []}
      },
      %{
        name: "stores-list",
        description: "The stores list with a mix of active and archived stores.",
        component: "Stores/Index",
        ready: "#stores-page",
        shared: shared_authenticated(),
        props: %{
          stores: [
            %{
              id: @store_prod_id,
              name: "prod-config",
              full_name: "journey-acme/prod-config",
              status: :active,
              inserted_at: ~U[2026-05-02 10:00:00Z],
              expires_at: nil,
              entry_count: 812
            },
            %{
              id: @store_queue_id,
              name: "agent-queue",
              full_name: "journey-acme/agent-queue",
              status: :active,
              inserted_at: ~U[2026-06-14 15:30:00Z],
              expires_at: nil,
              entry_count: 47
            },
            %{
              id: @store_legacy_id,
              name: "legacy-imports",
              full_name: "journey-acme/legacy-imports",
              status: :archived,
              inserted_at: ~U[2025-11-20 08:05:00Z],
              expires_at: ~U[2026-08-01 00:00:00Z],
              entry_count: 3
            }
          ]
        }
      },
      %{
        name: "store-create",
        description: "The blank form for creating a new store.",
        component: "Stores/Create",
        ready: "#store-create-page",
        shared: shared_authenticated(),
        props: %{}
      },
      %{
        name: "audit-log",
        description: "A store's audit log — a page of ops with filters unset.",
        component: "Stores/AuditLog",
        ready: "#audit-log-page",
        shared: shared_authenticated(),
        props: %{
          store: %{
            id: @store_prod_id,
            name: "prod-config",
            full_name: "journey-acme/prod-config"
          },
          ops: [
            %{
              store_seq: 1842,
              op: "set",
              path: "flags.checkout_v2",
              value: true,
              device_id: "device-riley-macbook",
              inserted_at: ~U[2026-07-12 16:42:10Z]
            },
            %{
              store_seq: 1841,
              op: "delete",
              path: "flags.legacy_banner",
              value: nil,
              device_id: "device-ci-runner-04",
              inserted_at: ~U[2026-07-12 15:59:03Z]
            },
            %{
              store_seq: 1840,
              op: "merge",
              path: "settings.theme",
              value: %{"mode" => "dark", "accent" => "ember"},
              device_id: "device-riley-macbook",
              inserted_at: ~U[2026-07-12 09:11:27Z]
            },
            %{
              store_seq: 1839,
              op: "set",
              path: "flags.new_onboarding",
              value: false,
              device_id: "device-ci-runner-04",
              inserted_at: ~U[2026-07-11 22:03:55Z]
            },
            %{
              store_seq: 1838,
              op: "set",
              path: "limits.max_concurrent_jobs",
              value: 12,
              device_id: "device-agent-worker-1",
              inserted_at: ~U[2026-07-11 18:47:02Z]
            },
            %{
              store_seq: 1837,
              op: "merge",
              path: "integrations.slack",
              value: %{"channel" => "#deploys", "enabled" => true},
              device_id: "device-riley-macbook",
              inserted_at: ~U[2026-07-11 12:15:39Z]
            },
            %{
              store_seq: 1836,
              op: "delete",
              path: "flags.beta_search",
              value: nil,
              device_id: "device-ci-runner-04",
              inserted_at: ~U[2026-07-10 20:31:18Z]
            },
            %{
              store_seq: 1835,
              op: "set",
              path: "flags.checkout_v2",
              value: false,
              device_id: "device-riley-macbook",
              inserted_at: ~U[2026-07-10 09:02:44Z]
            }
          ],
          filters: %{path: "", device_id: "", op: "", since: ""},
          pagination: %{page: 1, limit: 50, total: 134, total_pages: 3}
        }
      },
      %{
        name: "webhooks-healthy",
        description: "A store's webhooks page — one active endpoint with successful deliveries.",
        component: "Stores/Webhooks",
        ready: "#webhooks-page",
        shared: shared_authenticated(),
        props: %{
          store: %{
            id: @store_prod_id,
            name: "prod-config",
            full_name: "journey-acme/prod-config"
          },
          webhooks: [
            %{
              id: @webhook_healthy_id,
              url: "https://hooks.journeys-acme.example.com/dust",
              active: true,
              last_delivered_seq: 1842,
              failure_count: 0,
              created_at: ~U[2026-05-03 11:00:00Z],
              deliveries: [
                %{
                  store_seq: 1842,
                  status_code: 200,
                  response_ms: 84,
                  error: nil,
                  attempted_at: ~U[2026-07-12 16:42:11Z]
                },
                %{
                  store_seq: 1841,
                  status_code: 200,
                  response_ms: 92,
                  error: nil,
                  attempted_at: ~U[2026-07-12 15:59:04Z]
                },
                %{
                  store_seq: 1840,
                  status_code: 200,
                  response_ms: 77,
                  error: nil,
                  attempted_at: ~U[2026-07-12 09:11:28Z]
                }
              ]
            }
          ],
          new_webhook: nil
        }
      },
      %{
        name: "webhooks-failing",
        description:
          "A store's webhooks page — a disabled endpoint with failed deliveries, ready to reactivate.",
        component: "Stores/Webhooks",
        ready: "#webhooks-page",
        shared: shared_authenticated(),
        props: %{
          store: %{
            id: @store_queue_id,
            name: "agent-queue",
            full_name: "journey-acme/agent-queue"
          },
          webhooks: [
            %{
              id: @webhook_failing_id,
              url: "https://example-worker.internal.test/hooks/dust",
              active: false,
              last_delivered_seq: 902,
              failure_count: 5,
              created_at: ~U[2026-04-18 09:20:00Z],
              deliveries: [
                %{
                  store_seq: 907,
                  status_code: nil,
                  response_ms: nil,
                  error: "timeout",
                  attempted_at: ~U[2026-07-09 04:12:03Z]
                },
                %{
                  store_seq: 906,
                  status_code: 500,
                  response_ms: 1204,
                  error: nil,
                  attempted_at: ~U[2026-07-08 19:44:51Z]
                },
                %{
                  store_seq: 905,
                  status_code: 500,
                  response_ms: 1189,
                  error: nil,
                  attempted_at: ~U[2026-07-08 13:02:20Z]
                },
                %{
                  store_seq: 904,
                  status_code: nil,
                  response_ms: nil,
                  error: "connection refused",
                  attempted_at: ~U[2026-07-07 22:17:36Z]
                },
                %{
                  store_seq: 903,
                  status_code: 503,
                  response_ms: 340,
                  error: nil,
                  attempted_at: ~U[2026-07-07 10:05:59Z]
                }
              ]
            }
          ],
          new_webhook: nil
        }
      },
      %{
        name: "tokens-empty",
        description: "The API tokens list before any token has been created.",
        component: "Tokens/Index",
        ready: "#tokens-page",
        shared: shared_authenticated(),
        props: %{tokens: []}
      },
      %{
        name: "tokens-list",
        description: "The API tokens list with a scoped token and an all-stores token.",
        component: "Tokens/Index",
        ready: "#tokens-page",
        shared: shared_authenticated(),
        props: %{
          tokens: [
            %{
              id: @token_ci_id,
              name: "ci-deploy-key",
              store_label: "2 stores",
              store_access_mode: :selected,
              stores: [
                %{id: @store_prod_id, name: "prod-config"},
                %{id: @store_queue_id, name: "agent-queue"}
              ],
              scopes: ["stores:read", "entries:read", "entries:write", "audit:read"],
              permissions: %{read: true, write: true},
              inserted_at: ~U[2026-06-01 08:00:00Z],
              last_used_at: ~U[2026-07-12 16:40:00Z]
            },
            %{
              id: @token_mirror_id,
              name: "read-only-mirror",
              store_label: "All stores",
              store_access_mode: :all,
              stores: [],
              scopes: ["stores:read", "entries:read", "files:read", "webhooks:read", "audit:read"],
              permissions: %{read: true, write: false},
              inserted_at: ~U[2026-03-15 12:00:00Z],
              last_used_at: nil
            }
          ]
        }
      },
      %{
        name: "token-create",
        description: "The token creation form — store access and scopes.",
        component: "Tokens/Create",
        ready: "#token-create-page",
        shared: shared_authenticated(),
        props: %{
          stores: [
            %{id: @store_prod_id, name: "prod-config"},
            %{id: @store_queue_id, name: "agent-queue"},
            %{id: @store_legacy_id, name: "legacy-imports"}
          ],
          scope_definitions: AccessTokens.scope_definitions()
        }
      },
      %{
        name: "token-created",
        description: "The one-time token reveal screen right after creation.",
        component: "Tokens/Created",
        ready: "#token-created-page",
        shared: shared_authenticated(),
        props: %{
          raw_token: "dust_tok_EXAMPLEexampleEXAMPLEexample000000000000",
          token: %{
            id: @token_created_id,
            name: "ci-deploy-key",
            store_label: "2 stores",
            store_access_mode: :selected,
            stores: [
              %{id: @store_prod_id, name: "prod-config"},
              %{id: @store_queue_id, name: "agent-queue"}
            ],
            scopes: ["stores:read", "entries:read", "entries:write", "audit:read"],
            permissions: %{read: true, write: true}
          }
        }
      },
      %{
        name: "settings",
        description: "Organization settings — members, connected AI clients, and billing.",
        component: "Settings/Index",
        ready: "#settings-page",
        shared: shared_authenticated(),
        props: %{
          organization: %{
            id: @org_id,
            name: "Acme Robotics",
            slug: "journey-acme",
            inserted_at: ~U[2026-02-10 09:00:00Z]
          },
          members: [
            %{
              id: @user_id,
              email: "riley@journeys.dustlayer.test",
              name: "Riley Journey",
              role: :owner,
              is_you: true,
              inserted_at: ~U[2026-02-10 09:00:00Z]
            },
            %{
              id: @member_other_id,
              email: "sam@journeys.dustlayer.test",
              name: "Sam Carter",
              role: :member,
              is_you: false,
              inserted_at: ~U[2026-03-04 14:20:00Z]
            }
          ],
          can_manage_members: true,
          mcp_sessions: [
            %{
              id: @mcp_session_id,
              client_name: "Claude Desktop",
              client_version: "0.14.2",
              last_activity_at: ~U[2026-07-12 16:40:00Z],
              expires_at: ~U[2026-08-11 16:40:00Z]
            }
          ],
          billing: %{
            plan: "free",
            configured: true,
            subscription: nil
          }
        }
      },
      %{
        name: "oauth-consent",
        description: "The MCP client consent screen shown before authorizing an AI client.",
        component: "OAuth/Authorize",
        ready: "#oauth-consent-page",
        shared: shared_authenticated(),
        props: %{
          # DustWeb.MCPAuthController does not yet persist a display name for
          # DCR clients — it falls back to the raw client_id, so client_name
          # and client_id are identical here, matching real behavior today.
          client_id: "client_3f9a2b71-0000-4000-8000-000000000099",
          client_name: "client_3f9a2b71-0000-4000-8000-000000000099",
          redirect_uri: "https://claude.ai/api/mcp/auth_callback",
          user_email: "riley@journeys.dustlayer.test",
          flow: "fixture-flow-token"
        }
      }
    ]
  end
end
