# Customer-journey visibility

Customer experience is treated here as development infrastructure, not as an
occasional manual QA exercise. Any moment a Dust customer can live through is
reachable in one click, as the customer who lives it, in the real application.

Start at **<http://localhost:7755/dev/journeys>** — the cockpit.

## The customer tasks

Journeys are named in the customer's language. Routes describe the application;
tasks describe why anyone opens it.

| Task | Moments |
| --- | --- |
| Decide whether this product is for me | landing, pricing |
| Create an account and get oriented | register, sign in, first dashboard |
| Start the primary task: keep state in a store | empty library, create a store, inspect live state |
| Understand what is happening to my data | recent activity, audit log |
| Get events out to my systems, and recover when they stop | healthy webhook, **recover a switched-off webhook** |
| Connect automated tools | tokens, mint a token, connected MCP clients |
| Manage payment, people, and preferences | settings, billing, the return visit |

Every step declares the outcome the customer should reach — not the markup it
should contain. "Notice delivery is switched off, understand why, and get it
running again without losing the backlog" survives a redesign; "the page says
Re-enable" does not.

The uncomfortable branches are first-class: the empty workspace with nothing to
show, the endpoint that failed five times and got switched off, the customer who
leaves and comes back tomorrow.

## Three levels of truth

**Level 1 — visual fixtures.** `/dev/journeys/fixtures/<name>` renders a real
page component with deterministic props. No database, no session, no websocket.
Fast and stable, for layout, typography, breakpoints, and state variants
(empty / loading / error / complete). Seventeen of them, listed in the cockpit.

**Level 2 — real scenario entry.** `/dev/journeys/enter/<journey>/<step>`
provisions a genuine user with genuine persisted records, creates a genuine
session, and redirects into the ordinary production route. This exercises what
fixtures cannot: cookies, CSRF, real controller serialization, navigation, app
chrome, database queries, webhook history, return visits.

> The bypass is only the doorway. Once inside, the application behaves normally.

**Level 3 — action recipes.** Direct entry proves a moment *exists*. It does not
prove a customer can get from one moment to the next. Recipes click, type,
submit, follow redirects, and assert the outcome — a store name is accepted and
its detail page opens; a dead webhook can be revived from the page that reports
it. Declared in the registry, executed by `bin/journey verify`.

## Personas

| Persona | State |
| --- | --- |
| `visitor` | Signed out. Deciding whether Dust is for them. |
| `new` | Signed up moments ago. Empty workspace, nothing to show. |
| `returning` | Three stores with real state and history, a healthy webhook, an API token, a teammate, Claude Desktop connected over MCP. |
| `recovering` | A store whose webhook failed five times and was switched off. Work is piling up undelivered. |

Personas persist realistic *relationships*, not disconnected display records: the
returning customer's audit log shows the ops that produced their current state,
and their webhook's delivery history refers to those same sequence numbers.

Entering a step re-provisions its persona, so a step always starts from the same
state no matter what the last visit did to it.

## Tooling

```sh
bin/journey list                      # every journey, step, persona, recipe, fixture
bin/journey open deliver.recover_webhook   # open that moment in a real browser
bin/journey open dashboard-empty      # or a fixture by name
bin/journey verify                    # drive every step, recipe, and fixture
bin/journey verify deliver            # one journey
bin/journey verify --json             # machine-readable report
bin/journey verify --headed           # watch it happen

bin/snapshot-page /dev/journeys --wait-for '#journey-cockpit' --out tmp/review/cockpit.png
bin/snapshot-page /journey-acme/stores --viewport 390x844 --dark --full-page
```

Both tools take `--base-url` (or `JOURNEY_BASE_URL`), so they work unchanged in
an ordinary checkout, a worktree, or CI. Neither hardcodes a journey: they read
`/dev/journeys/manifest.json`, which is generated from the registry.

They drive the Chromium that Playwright manages, which needs fetching once:

```sh
bun install                        # in server/
bunx playwright install chromium
```

That indirection is deliberate: your everyday Chrome auto-updates on its own
schedule and can drift out of step with the installed `playwright-core`, whereas
Playwright's own Chromium is version-matched and reproducible across machines.
Point `--chrome`/`CHROME_PATH` at a specific binary when you deliberately want to
reproduce something in it.

Run them from an ordinary terminal. A sandboxed process (some agent harnesses,
locked-down CI images) may be unable to spawn a browser at all — every binary
aborts at startup before the tool gets a chance to speak to it.

`verify` gives each step a fresh browser context and fails it on page
exceptions, console errors, failed local requests, a non-success navigation, or
a ready landmark that never appeared. The only whitelisted noise is Vite's
live-reload probe, listed explicitly at the top of `bin/journey`. 4xx responses
and console errors are never ignored broadly.

## One registry, no drift

Every step is defined exactly once, in `lib/dust/journeys/registry.ex`. The
cockpit, the CLI, and `/dev/journeys/manifest.json` are all generated from it, so
the documentation, the automation, and the dev UI cannot drift apart. Adding a
moment means adding a step there — nothing else needs to be taught about it.

## Landmarks

Customer surfaces carry stable DOM ids: `#landing-page`, `#dashboard-page`,
`#stores-page`, `#store-detail-page`, `#audit-log-page`, `#webhooks-page`,
`#tokens-page`, `#settings-page`, `#reactivate-webhook`, `#create-store-submit`,
and so on. They are the contract for automation, screenshots, accessibility
inspection, and detecting unintended redirects. Prefer them over text
assertions: copy changes constantly, outcomes don't.

## Safety

- The routes are compiled only in dev and test (a `Mix.env()` gate in the
  router, not a config flag — so a production build cannot switch them on, by
  accident or otherwise). Production binaries do not contain them.
- Entry goes through the normal browser pipeline and creates an ordinary session
  token, so session, CSRF, and authentication behave exactly as in production.
  Destinations stay inside their existing authenticated route scope.
- Personas own a reserved slice of the database: an `@journeys.dustlayer.test`
  email and a `journey-*` org slug. `Personas.reset/2` asserts on both markers
  and refuses outright to run against anything else, so a developer's real work
  in the same database is never touched.
- Entering a scenario never triggers paid external work. Webhook deliveries are
  seeded as history rather than fired at a live endpoint.
- Tokens are never real: the fixture token is visibly fake, and seeded raw
  tokens are discarded at creation.

## Reviewing like a customer

Automation establishes that a moment exists and functions. It cannot tell you
whether it makes sense. Walk the journey and ask: can I tell where I am? Is the
primary action obvious? Is cost understandable? Can I safely leave? Does the next
page keep my context? Is recovery actionable? Does "ready" deliver something
real? Could I find this again tomorrow?

The findings that matter usually live in the transitions, not the pages.
