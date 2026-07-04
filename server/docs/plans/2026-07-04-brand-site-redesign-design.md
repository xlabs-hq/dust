# Dust brand & landing site redesign

*2026-07-04 — validated with James via brainstorming session.*

## Positioning

**Audience:** indie hackers and solo devs running several small apps, scripts,
blogs, and agents. Secondary: AI-agent builders, Elixir/Phoenix devs.

**The one idea:** shared state disappears as a problem.

> Dust is a reactive global map. Write a value on one machine and it exists on
> all of them — your blog, your scripts, your agents. Like Tailscale made
> networking disappear, Dust makes shared state disappear.

AI is a feature, not the headline. The old tagline "Reactive state for AI
agents" is retired.

## Voice: quiet magic

1. Short declarative sentences. No exclamation marks, ever.
2. Concrete and domestic: "your blog," "your laptop," "your agents" — never
   "workloads," "solutions," "seamless."
3. Show, don't claim. The word "magic" appears zero times on the site; the
   feeling appears everywhere. No "blazingly fast."
4. AI as a possessive, not a wave: "your agents can read it too."
5. Honesty as style: MIT, take your data and leave, pricing stated plainly.

## Copy deck

**Title/meta:** `Dust — write it once, it's everywhere`

**Hero:**

> # Write it once. It's everywhere.
>
> Dust is a global reactive map for your apps, scripts, and agents. Put a
> value in from your laptop; watch it appear on your blog, in your workers,
> in Claude. No sync code. No glue. Just state that's simply there.

CTAs: **Start free** · **Star on GitHub**

**Section labels** (small caps, mono): HOW IT WORKS · THE CODE · YOUR AGENTS ·
NOTHING TO TRUST · PRICING

**How it works (3 steps):** create a store → write data → everything reacts
(tighten existing copy, keep the facts).

**Code section caption:** "Reads never touch the network. Writes sync in the
background. Offline? It catches up."

**Agents section:** "Your agents live here too." Keep the existing
plain-English MCP examples (deploy flag, feature-flag inspection, task
queue). One-URL OAuth setup. 19 tools in a mono strip.

**Trust section:** "You shouldn't have to trust a state layer. So you don't
have to." — MIT open source, export/clone/leave anytime, audit log and
rollback.

**Pricing:** Free / Pro / Team from `lib/dust/billing/limits.ex` (1 store /
1k keys / 100MB / 7-day retention; unlimited / 100k / 10GB / 30-day;
unlimited / 1M / 100GB / 365-day). Free $0 / Pro $12 / Team $49, flat per
org per month, two months free yearly, beta prices locked in for life.
Basis: marginal cost ≈ $0.50–1.50/mo (Pro) and $4–8/mo (Team) — storage on
R2/S3 plus amortized BEAM compute — priced for ~85–90% gross margin,
deliberately under the $25 competitor cluster (Supabase/Convex/Liveblocks).

## Page architecture

Nav → Hero (+ signature demo) → How it works → Code tabs → In the wild
(case studies: rtsrc single-flight cost dedupe, james/blog publish-by-
saving) → Agents/MCP → Trust/open-source → Pricing → Footer.

**Case-study guardrails (from rtsrc docs):** no articles/day numbers exist;
rtsrc kept R2 (don't claim removed storage); never ran Redis; single-flight
is at-least-once, not exactly-once; shipped API is `Dust.single_flight`
(not `Dust.once`). Source: docs/plans/2026-06-27-rtsrc-* in the monorepo.

**Signature demo (hero):** a terminal types
`dust put james/blog posts/hello '{"title": "Hello"}'`; an amber pulse
travels; three surfaces light in sequence — a blog card renders, a worker
logs the event, a Claude chat replies "I can see your new post." Scripted
loop, pure React + CSS. Honest theater.

**Code tabs:** Elixir / TypeScript / CLI live; Ruby and Python tabs present,
marked "soon." Ten lines each: put, get, subscribe.

## Visual system

- **Canvas:** warm near-black `oklch(16% 0.01 80)`. Landing is always dark;
  the app keeps its existing shadcn light/dark themes.
- **Accent:** amber-gold ~`oklch(80% 0.14 75)`, deeper for the CTA. Used
  sparingly: CTA, arriving values, key nouns, mote glints.
- **Motes:** one canvas, 60–90 particles, 1–2.5px, slow drift with slight
  upward float, a few amber glints. Densest at the hero, fading down-page.
  Disabled under `prefers-reduced-motion`. No libraries.
- **Type:** Space Grotesk (display), IBM Plex Mono (code/labels), system sans
  (body). Self-hosted woff2, bundled — no CDN.
- **Logo:** `logo-dark.svg` in the nav. Optional hero flourish: motes drift
  into the logo's pixel-grid positions once on load.
- **Components:** 1px warm-gray hairline borders (~12% alpha), soft amber
  hover glow, generous vertical rhythm.

## Implementation

- Rebuild `assets/js/pages/Landing.tsx`; extract sections to
  `assets/js/components/marketing/` (Nav, Hero, HeroDemo, Motes, HowItWorks,
  CodeTabs, AgentsSection, TrustSection, Pricing, Footer).
- Marketing tokens scoped in `app.css` (e.g. `.marketing` class) so app
  themes are untouched. `@font-face` + vendored woff2.
- Pricing limits copied as static content with a comment pointing at
  `limits.ex`.
- Meta/OG tags updated to the new tagline.
- Verify: `mix precommit`, landing controller test, real-browser pass
  (mobile widths, reduced-motion).

## Follow-ups (out of scope this pass)

- Copy the MIT LICENSE into the server repo (only the monorepo root has one).
- Auth pages / app Shell brand pass (logo in Shell, favicons, OG image).
- Dollar pricing when it exists.
