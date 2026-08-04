# A Reusable Approach to Customer-Journey Visibility

The core idea is to treat customer-journey visibility as development
infrastructure—not an occasional manual QA exercise.

We use two complementary systems:

1. **Deterministic screenshot surfaces** for fast visual iteration.
2. **A real customer journey lab** for experiencing authentication, persisted
   state, navigation, recovery, and outcomes exactly as customers do.

## 1. Start with customer tasks

Before mapping routes, write a short catalogue in customer language:

- Decide whether this product is for me.
- Create an account and get oriented.
- Start the primary task.
- Understand what is happening.
- Approve cost or another decision.
- Recover when work stops.
- Find and use the result.
- Return later and continue.
- Manage payment and preferences.
- Connect automated tools.

Each task gets an explicit outcome. This prevents the journey map from becoming
a sitemap: routes describe the application, while tasks describe why customers
use it.

Then decompose each end-to-end task into moments:

```text
Intent → Entry → Action → Waiting → Decision → Result → Return
```

Include uncomfortable branches such as empty states, expired links,
insufficient funds, processing failures, and partially completed work.

## 2. Build three levels of truth

### Level 1: Visual fixtures

Create development-only screenshot routes that render production components
with deterministic props.

These are ideal for:

- layout and typography;
- responsive breakpoints;
- light/dark themes;
- locale and RTL testing;
- empty, loading, error, and completed variants;
- image generation and design comparison.

They should be fast, stable, and normally require no database or
authentication.

### Level 2: Real scenario entry points

Create a separate development-only journey system that provisions genuine
users and persisted records, creates a valid session, and redirects into the
normal production route.

This exercises:

- cookies and authentication;
- CSRF and CORS;
- real controller serialization;
- navigation and app chrome;
- database queries;
- billing history;
- progress states;
- return visits;
- settings and account actions.

The bypass is only the doorway. Once inside, the application behaves normally.

### Level 3: Action-based exercises

Direct entry makes individual moments inspectable, but it does not prove
continuity. Add browser exercises that click, type, submit, follow redirects,
and verify the customer outcome.

A critical journey should eventually prove:

- the source was accepted;
- money or consent was handled correctly;
- processing state was understandable;
- recovery preserved progress;
- “ready” produced a genuine playable, readable, or downloadable artifact.

## 3. Use deterministic personas

Define a small set of reusable customer states:

- Curious visitor
- Customer joining
- New customer with an empty library
- Returning customer with mixed work
- Customer awaiting a quote
- Customer with paused work and no credit
- Customer with completed results

Use reserved development identities and reset only their owned records. Never
alter arbitrary development users.

Persist realistic relationships—not disconnected display records. For example,
a translated book should have its translation plan, language, billing state,
and actual export artifact.

External services are the natural fixture boundary. Authentication, application
data, and customer routes should remain real; paid model calls, payment
providers, email delivery, and expensive processing can use deterministic
development adapters.

## 4. Keep one machine-readable journey registry

Define each journey step once:

```json
{
  "journey": "book",
  "step": "approve_quote",
  "persona": "returning",
  "outcome": "Understand the estimate and explicitly decide",
  "entry_path": "/__journeys__/enter/book/approve_quote",
  "ready": "#quote-card"
}
```

Generate both the visual cockpit and browser tooling from this registry.

This prevents the documentation, automation, and development UI from drifting
apart.

Useful commands look like:

```sh
bin/journey list
bin/journey open book.approve_quote
bin/journey verify book
bin/journey verify --screenshots --json
```

Support a configurable base URL so the same tools work in ordinary checkouts,
worktrees, and CI.

## 5. Add stable product landmarks

Give important customer surfaces explicit DOM IDs:

```text
#home-dashboard
#library-page
#document-upload-page
#quote-card
#resume-translation
#billing-page
#settings-page
```

These landmarks are useful for:

- browser automation;
- controller and interaction tests;
- screenshots;
- accessibility inspection;
- detecting unintended redirects.

Prefer outcome assertions over raw text. Text changes frequently; “the quote
card is present and approval reached the translating state” is a durable
contract.

## 6. Make screenshotting effortless

Provide one arbitrary-page command:

```sh
bin/snapshot-page http://localhost:4000/path \
  --wait-for '#page-landmark' \
  --viewport 1440x1000 \
  --out tmp/review/page.png
```

Useful options include:

- viewport and device scale;
- full-page or viewport-only capture;
- readiness selector;
- extra paint delay;
- Chrome executable;
- strict or permissive browser-error handling.

For systematic visual coverage, maintain a screenshot manifest spanning:

- page/state;
- desktop/mobile;
- light/dark;
- representative locales;
- at least one RTL script;
- long translated strings.

## 7. Fail on meaningful browser problems

Each journey step should use a fresh browser context and capture:

- page exceptions;
- console errors;
- failed local requests;
- non-success navigation responses;
- final URL;
- elapsed time;
- screenshot or trace on failure.

Whitelist only known development infrastructure noise, such as a live-reload
probe aborted when the context closes. Never broadly ignore 4xx responses or
console errors.

Some expected failures—such as an intentional insufficient-funds response—belong
in an action recipe as declared outcomes.

## 8. Build a visual journey cockpit

The cockpit should show:

- the customer-task catalogue;
- personas;
- end-to-end paths;
- each step’s intended outcome;
- direct “Open as customer” actions;
- readiness landmarks;
- a link to the machine manifest.

This makes customer experience visible to designers, engineers, product owners,
and automated agents without requiring knowledge of the database or route
structure.

## 9. Review like a customer

Automation establishes that a moment exists and functions. Human review asks
whether it makes sense.

For every workflow, inspect:

- Can I tell where I am?
- Is the primary action obvious?
- Does the page use customer language?
- Is cost understandable?
- Can I safely leave?
- Does the next page retain my context?
- Is recovery actionable?
- Does “ready” actually deliver value?
- Can I find this again tomorrow?

Our most useful findings came from transitions, not individual pages: a quote
deferral entering a duplicate library, Billing forgetting which work needed
funds, and a “completed” fixture lacking an actual result.

## 10. Keep it safe

- Compile-gate all bypass routes out of production.
- Use the normal browser pipeline so session, CSRF, and application behaviour
  remain authentic.
- Keep customer destinations inside their existing authenticated route scope.
- Reset only reserved journey identities.
- Never weaken authentication or CORS for automation.
- Never expose tokens or private source content in screenshots or logs.
- Do not trigger paid external work merely by entering a scenario.
- Make genuine state-changing actions explicit.

The resulting system creates a tight loop:

```text
Map the customer task
→ enter any moment instantly
→ experience the real application
→ capture evidence
→ improve the weakest handoff
→ automate the outcome
→ keep it visible forever
```

That combination—fast visual fixtures, real customer sessions, and action-based
workflow proof—is what makes the approach both pleasant for daily design work
and trustworthy for end-to-end product decisions.
