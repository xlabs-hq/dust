# Stripe billing for Dust

*2026-07-04 — validated architecture; adapts plumbing (not the model) from
the gentility wallet implementation in ~/Desktop/elixir/root.*

## Principle

Stripe owns the subscription; Dust owns entitlements. Plan changes flow
through exactly one pathway — Stripe webhook → Oban worker →
`Organization.plan_changeset` — never from checkout redirects or write
responses. This is the same single-truth-pathway rule the sync engine
follows.

## Goals / non-goals

**Goals:** paid Pro ($12) and Team ($49) subscriptions, monthly + yearly
(two months free), beta price lock via dedicated Stripe Price objects,
cancel/downgrade/failed-payment lifecycle, zero custom payment UI.

**Non-goals (v1):** usage metering, wallets/credits, coupons (Stripe promo
codes in Checkout cover this), seat counting, invoicing UI (Customer
Portal), a plans DB table (`Dust.Billing.Limits` stays compile-time).

## Architecture

```
Settings UI ──POST /:org/billing/checkout──▶ Stripe Checkout (hosted)
           ──POST /:org/billing/portal────▶ Stripe Customer Portal (hosted)

Stripe ──POST /webhooks/stripe──▶ StripeWebhookController
  verify signature → insert stripe_events (unique event id) → enqueue Oban
  → 200 within the request

StripeEventWorker (Oban)
  re-fetch subscription from Stripe (never trust event ordering)
  → upsert billing_subscriptions
  → derive plan from price-ID map
  → Accounts.change_organization_plan (plan_changeset)

BillingReconciliationWorker (Oban cron, nightly)
  list active Stripe subscriptions ↔ local rows; log + repair drift
```

## Data model

`organizations` gains `stripe_customer_id :string` (nullable, unique).
Customer created lazily at first checkout, `metadata.organization_id` set.

New table `billing_subscriptions` (one live row per org):
- `organization_id` (unique index), `stripe_subscription_id` (unique),
  `status` (`active|trialing|past_due|canceled|incomplete|...` — Stripe's
  vocabulary, stored verbatim), `price_id`, `plan` (derived, for display),
  `interval` (`month|year`), `current_period_end :utc_datetime`,
  `cancel_at_period_end :boolean`.

New table `stripe_events` (idempotency ledger):
- `stripe_event_id` (unique index), `type`, `payload :map`,
  `processed_at :utc_datetime` (null until the worker finishes).

## Price mapping

Four env vars, resolved in runtime.exs into config:

```
STRIPE_PRICE_PRO_MONTHLY / STRIPE_PRICE_PRO_YEARLY
STRIPE_PRICE_TEAM_MONTHLY / STRIPE_PRICE_TEAM_YEARLY
```

`Dust.Billing.Stripe.plan_for_price(price_id)` → `"pro" | "team" | nil`.
Unknown price → log loudly, leave plan untouched (a later, higher price
created for post-beta pricing must be added to config before use).

Beta lock-in: these four Price objects ARE the beta prices. Raising prices
later means creating new Price objects; existing subscriptions keep the
old ones. No code needed to honor the promise.

## Event handling

Subscribed webhook events (configured in the Stripe dashboard):
`checkout.session.completed`, `customer.subscription.created`,
`customer.subscription.updated`, `customer.subscription.deleted`.

Worker logic (idempotent; safe under replay and reorder):
1. `checkout.session.completed` → persist `stripe_customer_id` on the org
   (from `client_reference_id` = org id), then treat as a subscription
   event using `session.subscription`.
2. Any subscription event → `Stripe.Subscription.retrieve/1` (live state,
   not event payload) → upsert `billing_subscriptions`.
3. Effective plan: status in `active|trialing|past_due` → plan from price
   map (past_due keeps entitlements while Stripe Smart Retries run);
   any other status or no subscription → `"free"`.
4. If effective plan ≠ `organization.plan` →
   `Accounts.change_organization_plan/2` (wraps `plan_changeset`).
5. Mark event `processed_at`.

Failure modes:
- Payment fails → `past_due` (grace, plan kept) → Stripe exhausts retries
  → `customer.subscription.deleted` → free.
- Cancel in Portal → `cancel_at_period_end: true` (plan kept until period
  end; Settings shows "ends on ...") → deleted event at period end → free.
- Downgrade to free over limits: existing `Limits` checks block *new*
  writes/stores over quota; nothing is deleted. Already the behavior.
- Missed webhook → nightly reconciliation repairs; Stripe also retries
  webhook delivery for 3 days.

## Web surface

- `POST /webhooks/stripe` — public pipeline, raw-body plug (signature
  verification needs the unparsed body; add a body-reader that caches
  `conn.assigns.raw_body` for this path only).
- `POST /:org/billing/checkout` (authed, org member) — body: `plan`,
  `interval`. Creates Checkout Session (`mode: subscription`,
  `client_reference_id: org.id`, existing customer if present,
  `allow_promotion_codes: true`, success/cancel URLs → org settings).
  Returns the session URL; the React page redirects.
- `POST /:org/billing/portal` (authed) — Portal session, returns URL.
- Settings page gains a Billing panel: current plan, renewal/cancel date,
  Upgrade buttons (→ checkout), Manage billing (→ portal). Landing page
  needs no change; CTAs already funnel to signup.

## Modules

- `Dust.Billing.Stripe` — checkout/portal session creation, price map,
  subscription upsert + plan derivation (pure functions where possible).
- `Dust.Billing.Subscription`, `Dust.Billing.StripeEvent` — schemas.
- `DustWeb.StripeWebhookController` — verify (`Stripe.Webhook.construct_event/3`),
  record, enqueue, 200. Mirrors the WorkOS webhook controller shape.
- `Dust.Workers.StripeEvent` — Oban worker, queue `:billing`, unique by
  `stripe_event_id`.
- `Dust.Workers.BillingReconciliation` — Oban cron `@daily`.
- Reuse from root: `StripeConfig`-style helper (`Dust.Billing.StripeConfig`),
  `{:stripity_stripe, "~> 3.3"}`.

## Config

`STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, four price IDs. All optional
in dev (billing panel shows "not configured"); `validate_config!` raises a
helpful message in prod boot when partially configured.

## Testing

- Webhook controller: fixture event JSON + a real v1 signature computed in
  the test with the test webhook secret (HMAC-SHA256 over
  `"#{timestamp}.#{payload}"`) — exercises verification for real. Assert:
  event row inserted, job enqueued, duplicate delivery → 200 + no second
  row/job.
- Worker: Bypass stubs `GET /v1/subscriptions/:id` (root's data-connector
  tests show the Bypass pattern). Cases: new sub → plan pro; price change
  pro→team; past_due keeps plan; deleted → free; unknown price → no
  change + log; replay → no duplicate effects.
- No try/rescue anywhere — tagged tuples and `with` chains (house rule).
- Fixtures, not factories.

## Operator checklist (Stripe dashboard)

1. Create products **Dust Pro** and **Dust Team**; under each, two prices:
   $12/mo + $120/yr (Pro), $49/mo + $490/yr (Team). Copy the four
   `price_...` ids into the `STRIPE_PRICE_*` env vars.
2. Developers → Webhooks → Add endpoint: `https://dustlayer.io/webhooks/stripe`
   with events `checkout.session.completed`,
   `customer.subscription.created|updated|deleted`. Copy the signing secret
   into `STRIPE_WEBHOOK_SECRET`.
3. Set `STRIPE_SECRET_KEY` (test key first).
4. Settings → Billing → Customer Portal: enable, allow cancel at period end
   and payment-method updates; disallow plan switches (or allow between the
   four configured prices only).
5. Test-mode end-to-end: upgrade with card `4242 4242 4242 4242`, verify org
   plan flips via webhook, cancel in portal, verify `cancel_at_period_end`
   shows in Settings, then delete at period end (use a test clock).
6. Swap in live keys.

## Rollout

1. Migration + schemas + config plumbing.
2. Webhook controller + worker + tests (core, ship-blocking).
3. Checkout/portal endpoints + Settings billing panel.
4. Reconciliation cron.
5. Stripe dashboard: products/prices, webhook endpoint, Portal config.
6. Manual test in Stripe test mode end-to-end, then live keys.
