# App + admin re-imagining

*2026-07-05 — grounded in a full inventory of both UIs. The user app is a
control panel when it should be a window: Dust's pitch is a live reactive
map, but the app shows metadata tables while the backend's richest
capabilities (rollback, export/diff/clone, presence-worthy device
tracking, webhook operations, usage limits) have no surface at all.*

## Principles

- **Show the magic, don't describe it.** Anywhere state can change under
  the user's feet, the UI should visibly react — that is the product.
- **Surface what's already built before building anything new.** Almost
  every gap below has a finished context function behind it.
- **Admin is a LiveView app; make it live.** Every admin page currently
  loads once at mount.

## Non-goals

- Admin authentication — handled structurally at the perimeter (Cloudflare
  Access + a Caddy CF-only guard on the admin hostname), so direct-to-origin
  traffic to the admin host is blocked. Do not add in-app auth.
- New sync-engine capabilities. Everything here is UI over existing
  contexts (plus small read-model helpers).
- Mobile-first work beyond keeping the existing responsive shell intact.

## User app re-imagining

### 1. Store page → live tree explorer (flagship)

Replace the flat first-100-entries table (silent truncation, no search)
with a two-pane explorer:

- Left: collapsible path tree built from `Sync.enum_entries` glob/range
  queries, loaded per-branch so large stores stay cheap. Glob search box.
- Right: value inspector for the selected key — pretty-printed JSON,
  type, seq, per-key history (from the op log filtered by path).
- **Liveness as the signature move:** the store already broadcasts on
  `ui:store:{full_name}`; instead of reloading the page, patch the tree
  and pulse the changed key (amber flash, consistent with the marketing
  motes). `dust put` from a terminal → the key blooms in the browser.

### 2. Presence — show who's here

- Add `Phoenix.Presence` tracking to the store channels (device id, kind:
  sdk/cli/mcp/web, connected_at).
- Store page gets a presence strip: "3 connected — laptop, rtsrc worker,
  Claude". Devices become nameable (small `Dust.Stores.Device` label
  field + inline rename).
- The dead `Home.tsx` (unrouted, hardcoded `--` values, including a
  never-implemented Connections card) is deleted; this feature replaces
  its ambition for real.

### 3. Time travel

- Seq scrubber on the store page: "view as of seq N" (read model via
  `Sync.Rollback` historical value/state), diff against now
  (`Sync.Diff`), and a rollback button with confirm (web parity with the
  `DustRollback` MCP tool).

### 4. Dashboard that answers "is everything okay?"

- Usage vs plan limits: bars for stores / keys-per-store / file storage
  (`Billing.Limits.for_plan`, `Stores.get_org_stats`,
  `Files.store_usage_bytes`). Quietly sells upgrades; today limits only
  appear as a rejection flash.
- Live activity feed: recent ops across the org's stores.
- Webhook health at a glance (failing endpoint count → link).

### 5. Close the half-open loops

- Webhooks page: ping/test button (API exists), reactivate for
  auto-disabled endpoints (`Webhooks.reactivate/1`), active toggle, edit
  URL, proper one-time secret reveal (match the Tokens `Created.tsx`
  pattern — today the secret is dumped in a flash message).
- Stores: delete + rename (router currently exposes only
  index/show/new/create), export/import/diff/clone UI over the existing
  API controllers.
- Settings: member invite / remove / role change (table is read-only
  today); connected MCP clients list with revoke
  (`Dust.MCP.Sessions.invalidate/1`).
- File browser for blob entries (`Dust.Files`).

### 6. Ergonomics layer

- ⌘K command palette: jump to store/key, create token, copy a
  `dust put` command for the current path.
- Breadcrumbs; Dashboard gets a real nav item (today it's only reachable
  via the logo).

## Admin re-imagining

### 1. Overview home (new `/`)

`/` currently dumps into the orgs table. New `HomeLive` answering "how's
the business, how's the system" in one screen:

- Business: org count (+ new this week), plan breakdown, MRR (computed
  from `billing_subscriptions` rows in entitled statuses; plan/interval →
  amount map lives in admin, display-only), user count.
- System: store count, total entries/ops, webhook endpoints failing
  (failure_count > 0 or inactive), Oban health (retryable + discarded
  counts by queue), recent orgs list.
- Orgs table moves to `/orgs` only.

### 2. Oban Web

Mount `oban_web ~> 2.12` at `/oban` in the admin router, nav link "Jobs".
Three queues and five cron workers (compaction, webhook catch-up, prune,
store expiry, billing reconciliation) currently run blind. Highest
value-per-hour item in this plan.

### 3. Billing surface

- `/billing`: subscriptions table (org, plan, interval, status,
  period end, cancel flag) + Stripe events inspector (type, processed_at,
  unprocessed highlighted) over the tables shipped 2026-07-04.
- Drift indicator: orgs whose `plan` disagrees with their subscription's
  derived plan.
- Guard the OrgDetail plan override: when an org has a live subscription,
  warn that the nightly reconciliation / next webhook will overwrite a
  manual change — the override is for comps and support, not billing.

### 4. Webhook health board

`/webhooks`: all endpoints across orgs with failure_count, inactive
(auto-disabled) status, last delivery error — see a customer's broken
integration before they do. Reactivate button.

### 5. Make admin live

- Streams + PubSub on stores/ops tables; overview KPIs refresh on a
  timer or telemetry events.
- Presence-backed "connected clients now" (depends on user-app §2).

### 6. Support tooling

- Token list + revoke on org/store detail (`AccessTokens.list_org_tokens`,
  `revoke_token`); MCP session revoke; user session revoke
  (`Accounts.delete_user_sessions/1`, currently unused).
- Store actions: export, trigger compaction, expire.
- Honest labels: "Global Op Log" returns nothing until a store is picked —
  rename to "Op Log" with a required store selector, or build a real
  cross-store aggregation later.

## Slices (build order)

1. **Admin: Oban Web + overview home** — small, immediate operator value.
2. **User: store live tree explorer** — the flagship; includes live
   patch/pulse instead of page reloads.
3. **User: dashboard usage-vs-limits + webhook loop-closing** (ping,
   reactivate, secret reveal) + delete dead `Home.tsx`.
4. **Admin: billing surface + webhook health board + op-log label fix.**
5. **User: presence + device naming** (channel Presence work), then the
   admin "connected now" view.
6. **User: time travel** (scrubber, diff, rollback).
7. **User: settings loops** (members, MCP clients), store
   delete/rename/export UI, ⌘K palette.

Each slice ships independently behind nothing — no flags needed; all are
additive UI.
