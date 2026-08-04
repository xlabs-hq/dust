import React from "react";
import { Head } from "@inertiajs/react";
import { CodeTabs } from "@/components/marketing/CodeTabs";
import { HeroDemo } from "@/components/marketing/HeroDemo";
import { Motes } from "@/components/marketing/Motes";
import { PixelMark } from "@/components/marketing/PixelMark";

const GITHUB_URL = "https://github.com/xlabs-hq/dust";

function Landing() {
  return (
    <>
      <Head>
        <title>Dust — write it once, it's everywhere</title>
        <meta
          name="description"
          content="Dust is a global reactive map for your apps, scripts, and agents. Write a value on one machine and it exists on all of them. Open source, MIT."
        />
        <meta property="og:title" content="Dust — write it once, it's everywhere" />
        <meta
          property="og:description"
          content="A global reactive map for your apps, scripts, and agents. No sync code. No glue. Open source, MIT."
        />
        <meta property="og:type" content="website" />
        {/* Cover overscroll and anchor jumps — the app layout's body is light */}
        <style>{`html, body { background-color: oklch(15% 0.012 75); }`}</style>
      </Head>

      <div
        id="landing-page"
        className="min-h-screen bg-night font-sans text-fog-dim antialiased selection:bg-ember/25 selection:text-fog"
      >
        {/* Nav */}
        <header className="relative z-10 mx-auto flex max-w-5xl items-center justify-between px-6 py-5">
          <a href="/" className="text-fog transition-colors hover:text-ember">
            <PixelMark cell={4} gap={1.5} />
          </a>
          <nav className="flex items-center gap-1 sm:gap-2">
            <NavLink href="#how-it-works" className="hidden sm:block">
              How it works
            </NavLink>
            <NavLink href="#pricing" className="hidden sm:block">
              Pricing
            </NavLink>
            <NavLink href="/api-docs">Docs</NavLink>
            <NavLink href={GITHUB_URL} external>
              GitHub
            </NavLink>
            <NavLink href="/auth/login" className="hidden sm:block">
              Sign in
            </NavLink>
            <a
              href="/auth/login"
              className="ml-2 rounded-lg bg-ember px-3.5 py-1.5 text-sm font-medium text-night transition-all hover:bg-ember-deep hover:shadow-[0_0_24px_-6px_rgba(255,199,115,0.6)]"
            >
              Get started
            </a>
          </nav>
        </header>

        {/* Hero */}
        <section className="relative overflow-hidden">
          <Motes />
          <div className="relative mx-auto max-w-5xl px-6 pt-20 pb-16 sm:pt-28">
            <h1 className="mx-auto max-w-3xl text-center font-display text-4xl font-bold tracking-tight text-fog motion-safe:animate-rise sm:text-5xl md:text-6xl">
              Write it once.
              <br />
              It&rsquo;s{" "}
              <span className="text-ember [text-shadow:0_0_30px_rgba(255,199,115,0.35)]">
                everywhere
              </span>
              .
            </h1>
            <p
              className="mx-auto mt-6 max-w-2xl text-center text-base leading-relaxed motion-safe:animate-rise sm:text-lg"
              style={{ animationDelay: "120ms" }}
            >
              Dust is a global reactive map for your apps, scripts, and agents.
              Put a value in from your laptop; watch it appear on your blog, in
              your workers, in Claude. No sync code. No glue. Just state that&rsquo;s
              simply <em className="text-fog not-italic">there</em>.
            </p>
            <div
              className="mt-10 flex items-center justify-center gap-3 motion-safe:animate-rise"
              style={{ animationDelay: "240ms" }}
            >
              <a
                href="/auth/login"
                className="rounded-lg bg-ember px-6 py-3 text-base font-medium text-night transition-all hover:bg-ember-deep hover:shadow-[0_0_32px_-6px_rgba(255,199,115,0.6)]"
              >
                Start free
              </a>
              <a
                href={GITHUB_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="rounded-lg border border-fog/15 px-6 py-3 text-base font-medium text-fog transition-colors hover:border-fog/30 hover:bg-fog/5"
              >
                Star on GitHub
              </a>
            </div>
            <p
              className="mt-6 text-center font-mono text-xs text-fog-faint motion-safe:animate-rise"
              style={{ animationDelay: "320ms" }}
            >
              Open source · MIT · Elixir, TypeScript &amp; CLI today — Ruby
              &amp; Python soon
            </p>

            <div
              className="mt-16 motion-safe:animate-rise sm:mt-20"
              style={{ animationDelay: "420ms" }}
            >
              <p className="mb-4 text-center font-mono text-xs tracking-[0.2em] text-fog-faint uppercase">
                one write, three worlds
              </p>
              <HeroDemo />
            </div>
          </div>
        </section>

        {/* How it works */}
        <section id="how-it-works" className="scroll-mt-16">
          <div className="mx-auto max-w-5xl px-6 py-24">
            <SectionLabel>How it works</SectionLabel>
            <div className="mt-10 grid gap-10 sm:grid-cols-3 sm:gap-8">
              <Step n="01" title="Create a store">
                A named home for your state — <Mono>james/blog</Mono>,{" "}
                <Mono>acme/config</Mono>. Scoped tokens control who reads and
                who writes.
              </Step>
              <Step n="02" title="Write from anywhere">
                Maps, counters, sets, files. Writes land locally first and sync
                in the background — offline just means later.
              </Step>
              <Step n="03" title="Everything reacts">
                Subscribe with glob patterns. One write, and every client,
                worker, and agent that cares finds out in milliseconds.
              </Step>
            </div>
          </div>
        </section>

        {/* The code */}
        <section className="border-t border-fog/8">
          <div className="mx-auto max-w-5xl px-6 py-24">
            <SectionLabel>The code</SectionLabel>
            <h2 className="mt-4 font-display text-3xl font-bold tracking-tight text-fog sm:text-4xl">
              Ten lines, no plumbing.
            </h2>
            <div className="mt-10">
              <CodeTabs />
            </div>
            <p className="mt-5 text-sm text-fog-faint">
              Reads never touch the network. Writes sync in the background.
              Offline? It catches up.
            </p>
          </div>
        </section>

        {/* Case studies */}
        <section className="border-t border-fog/8">
          <div className="mx-auto max-w-5xl px-6 py-24">
            <SectionLabel>In the wild</SectionLabel>
            <h2 className="mt-4 font-display text-3xl font-bold tracking-tight text-fog sm:text-4xl">
              Two stories from production.
            </h2>
            <div className="mt-10 grid gap-4 lg:grid-cols-[1.25fr_1fr] lg:gap-6">
              <div className="rounded-xl border border-fog/10 bg-night-raised/60 p-6 sm:p-7">
                <div className="font-mono text-[11px] tracking-[0.2em] text-fog-faint uppercase">
                  rtsrc · news ingestion
                </div>
                <h3 className="mt-3 font-display text-xl font-semibold text-fog">
                  Pay for the work once
                </h3>
                <p className="mt-3 text-sm leading-relaxed">
                  rtsrc scrapes news sources and OCRs government archives —
                  every run costs API credits or AI time, and production,
                  staging, and every node draw on the same budget. Each
                  expensive job is wrapped in <Mono>single_flight</Mono>: the
                  first caller works, everyone else rides the published
                  result. A page is polled once an hour no matter how many
                  environments watch it. A document is OCR&rsquo;d once, ever.
                </p>
                <div className="mt-4 overflow-x-auto rounded-lg border border-fog/10 bg-night-deep/90 px-4 py-3.5">
                  <pre className="font-mono text-xs leading-relaxed text-fog-dim">
                    <code>{`# One OCR per document — across every node and environment
Dust.single_flight(store, "artifacts/#{hash}", fn ->
  {:publish, download_and_ocr(hash)}
end, fresh_for: :infinity, lease_ttl: :timer.minutes(20))`}</code>
                  </pre>
                </div>
                <p className="mt-4 text-sm leading-relaxed text-fog-faint">
                  The hand-rolled lease, the planned outbox worker, the S3
                  freshness checks — deleted. Their sign-off called it
                  &ldquo;a net simplification of the consumer design.&rdquo;
                </p>
              </div>
              <div className="flex flex-col rounded-xl border border-fog/10 bg-night-raised/60 p-6 sm:p-7">
                <div className="font-mono text-[11px] tracking-[0.2em] text-fog-faint uppercase">
                  james/blog · publishing
                </div>
                <h3 className="mt-3 font-display text-xl font-semibold text-fog">
                  Publish by saving
                </h3>
                <p className="mt-3 text-sm leading-relaxed">
                  A post written on a laptop lands in <Mono>james/blog</Mono>.
                  The deployed site subscribes to <Mono>posts/*</Mono> and
                  rebuilds itself. No deploy, no CMS, no webhook wiring — the
                  blog is just another subscriber.
                </p>
                <p className="mt-3 text-sm leading-relaxed text-fog-faint">
                  The same shape fits anything live: a view counter, a comment
                  thread, a deploy flag. One write, every reader.
                </p>
                <div className="mt-auto pt-4">
                  <div className="overflow-x-auto rounded-lg border border-fog/10 bg-night-deep/90 px-4 py-3.5">
                    <pre className="font-mono text-xs leading-relaxed text-fog-dim">
                      <code>{`$ dust watch james/blog "posts/*"`}</code>
                    </pre>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </section>

        {/* Agents / MCP */}
        <section className="border-t border-fog/8">
          <div className="mx-auto max-w-5xl px-6 py-24">
            <SectionLabel>Your agents</SectionLabel>
            <h2 className="mt-4 font-display text-3xl font-bold tracking-tight text-fog sm:text-4xl">
              Your agents live here too.
            </h2>
            <p className="mt-4 max-w-2xl leading-relaxed">
              Dust is a remote{" "}
              <a
                href="https://modelcontextprotocol.io"
                target="_blank"
                rel="noopener noreferrer"
                className="text-fog underline decoration-fog/30 underline-offset-4 transition-colors hover:decoration-ember"
              >
                MCP
              </a>{" "}
              server. Point Claude, Cursor, or ChatGPT at one URL and your
              assistant reads and writes the same state as your apps — in plain
              English.
            </p>

            <div className="mt-10 grid gap-4 sm:grid-cols-3">
              <QuoteCard
                title="Update from chat"
                quote="Move my deploy flag for europe-west to true."
              >
                The flag flips. Every connected client picks it up instantly.
              </QuoteCard>
              <QuoteCard
                title="Inspect live state"
                quote="Show me every feature flag set in the last hour."
              >
                Claude reads the audit log and answers.
              </QuoteCard>
              <QuoteCard
                title="Coordinate agents"
                quote="Pick up the next task from the queue."
              >
                Agents share queues, scratchpads, and decisions through one
                store.
              </QuoteCard>
            </div>

            <div className="mt-8 flex flex-col gap-4 rounded-xl border border-fog/10 bg-night-raised/60 p-5 sm:flex-row sm:items-center sm:justify-between sm:p-6">
              <div>
                <div className="font-mono text-[11px] tracking-[0.2em] text-fog-faint uppercase">
                  MCP server URL
                </div>
                <code className="mt-1 block font-mono text-base break-all text-fog sm:text-lg">
                  https://dustlayer.io/mcp
                </code>
              </div>
              <p className="text-sm text-fog-faint sm:max-w-56 sm:text-right">
                OAuth on first use — no keys to paste. Scoped tokens for
                headless agents.
              </p>
            </div>

            <p className="mt-8 font-mono text-xs leading-relaxed text-fog-faint">
              get · put · merge · delete · enum · increment · add · remove ·
              log · rollback · put_file · fetch_file · export · import · clone
              · diff — <span className="text-fog-dim">19 tools in all</span>
            </p>
          </div>
        </section>

        {/* Trust */}
        <section className="border-t border-fog/8">
          <div className="mx-auto max-w-5xl px-6 py-24">
            <SectionLabel>Nothing to trust</SectionLabel>
            <h2 className="mt-4 max-w-2xl font-display text-3xl font-bold tracking-tight text-fog sm:text-4xl">
              You shouldn&rsquo;t have to trust a state layer.
              <span className="text-fog-faint"> So you don&rsquo;t have to.</span>
            </h2>
            <div className="mt-10 grid gap-10 sm:grid-cols-3 sm:gap-8">
              <Step title="Open source, MIT">
                The server, the SDKs, the protocol — all of it. Run ours or run
                your own; the code is the same.
              </Step>
              <Step title="Your data leaves with you">
                Export, clone, or diff a whole store with one command. No
                lock-in, by design.
              </Step>
              <Step title="Every write remembered">
                A full audit log with rollback. Any path — or the whole store —
                back to any point.
              </Step>
            </div>
          </div>
        </section>

        {/* Pricing */}
        <section id="pricing" className="scroll-mt-16 border-t border-fog/8">
          <div className="mx-auto max-w-5xl px-6 py-24">
            <SectionLabel>Pricing</SectionLabel>
            <h2 className="mt-4 font-display text-3xl font-bold tracking-tight text-fog sm:text-4xl">
              Fair, flat, and yours for life.
            </h2>
            <p className="mt-4 max-w-2xl leading-relaxed">
              One price per organization — no seats, no metering surprises.
              Join during the beta and your price never goes up.
            </p>

            {/* Limits mirror lib/dust/billing/limits.ex — keep in sync. */}
            <div className="mt-10 grid gap-4 sm:grid-cols-3">
              <PlanCard
                name="Free"
                price="$0"
                blurb="For trying it on something real"
                items={["1 store", "1,000 keys", "100 MB of files", "7-day history"]}
              />
              <PlanCard
                name="Pro"
                price="$12"
                blurb="For everything you run"
                featured
                items={[
                  "Unlimited stores",
                  "100,000 keys per store",
                  "10 GB of files",
                  "30-day history",
                ]}
              />
              <PlanCard
                name="Team"
                price="$49"
                blurb="For all of you"
                items={[
                  "Unlimited stores",
                  "1,000,000 keys per store",
                  "100 GB of files",
                  "365-day history",
                ]}
              />
            </div>
            <p className="mt-6 font-mono text-xs text-fog-faint">
              Prices per organization, per month. Two months free if you pay
              yearly. Beta prices are locked in for as long as you stay.
            </p>
          </div>
        </section>

        {/* Footer */}
        <footer className="border-t border-fog/8">
          <div className="mx-auto max-w-5xl px-6 py-16">
            <div className="flex flex-col gap-10 sm:flex-row sm:justify-between">
              <div>
                <span className="text-fog">
                  <PixelMark cell={3.5} gap={1.5} />
                </span>
                <p className="mt-4 max-w-60 text-sm leading-relaxed text-fog-faint">
                  A global reactive map. Built by{" "}
                  <a
                    href="https://xlabs.io"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-fog-dim transition-colors hover:text-fog"
                  >
                    xlabs.io
                  </a>
                  .
                </p>
              </div>
              <div className="grid grid-cols-2 gap-10 sm:gap-16">
                <FooterColumn
                  title="Docs"
                  links={[
                    { label: "API reference", href: "/api-docs" },
                    {
                      label: "README",
                      href: `${GITHUB_URL}#readme`,
                      external: true,
                    },
                    {
                      label: "Recipes",
                      href: `${GITHUB_URL}/tree/master/docs/recipes`,
                      external: true,
                    },
                    {
                      label: "Wire protocol",
                      href: `${GITHUB_URL}/tree/master/protocol`,
                      external: true,
                    },
                  ]}
                />
                <FooterColumn
                  title="SDKs"
                  links={[
                    {
                      label: "Elixir",
                      href: `${GITHUB_URL}/tree/master/sdk/elixir`,
                      external: true,
                    },
                    {
                      label: "TypeScript",
                      href: `${GITHUB_URL}/tree/master/sdk/typescript`,
                      external: true,
                    },
                    {
                      label: "CLI",
                      href: `${GITHUB_URL}/tree/master/cli`,
                      external: true,
                    },
                    { label: "GitHub", href: GITHUB_URL, external: true },
                  ]}
                />
              </div>
            </div>
            <p className="mt-12 font-mono text-xs text-fog-faint/70">
              MIT licensed. Take your data and leave, anytime.
            </p>
          </div>
        </footer>
      </div>
    </>
  );
}

function NavLink({
  href,
  external,
  className,
  children,
}: {
  href: string;
  external?: boolean;
  className?: string;
  children: React.ReactNode;
}) {
  return (
    <a
      href={href}
      target={external ? "_blank" : undefined}
      rel={external ? "noopener noreferrer" : undefined}
      className={[
        "rounded-md px-2.5 py-1.5 text-sm text-fog-dim transition-colors hover:text-fog",
        className ?? "",
      ].join(" ")}
    >
      {children}
    </a>
  );
}

function SectionLabel({ children }: { children: React.ReactNode }) {
  return (
    <div className="flex items-center gap-3">
      <span className="h-px w-6 bg-ember/60" />
      <span className="font-mono text-xs tracking-[0.25em] text-fog-faint uppercase">
        {children}
      </span>
    </div>
  );
}

function Step({
  n,
  title,
  children,
}: {
  n?: string;
  title: string;
  children: React.ReactNode;
}) {
  return (
    <div>
      {n && <div className="font-mono text-xs text-ember/70">{n}</div>}
      <h3 className="mt-2 font-display text-lg font-semibold text-fog">
        {title}
      </h3>
      <p className="mt-2 text-sm leading-relaxed">{children}</p>
    </div>
  );
}

function Mono({ children }: { children: React.ReactNode }) {
  return (
    <code className="rounded bg-fog/8 px-1.5 py-0.5 font-mono text-[0.85em] text-fog">
      {children}
    </code>
  );
}

function QuoteCard({
  title,
  quote,
  children,
}: {
  title: string;
  quote: string;
  children: React.ReactNode;
}) {
  return (
    <div className="rounded-xl border border-fog/10 bg-night-raised/60 p-5 transition-all duration-300 hover:border-ember/25 hover:shadow-[0_0_40px_-16px_rgba(255,199,115,0.25)]">
      <div className="font-mono text-[11px] tracking-[0.2em] text-fog-faint uppercase">
        {title}
      </div>
      <p className="mt-3 font-display text-[15px] leading-snug text-fog">
        &ldquo;{quote}&rdquo;
      </p>
      <p className="mt-3 text-sm leading-relaxed text-fog-faint">{children}</p>
    </div>
  );
}

function PlanCard({
  name,
  price,
  blurb,
  items,
  featured,
}: {
  name: string;
  price: string;
  blurb: string;
  items: string[];
  featured?: boolean;
}) {
  return (
    <div
      className={[
        "rounded-xl border p-6 transition-all duration-300",
        featured
          ? "border-ember/30 bg-night-raised shadow-[0_0_50px_-18px_rgba(255,199,115,0.3)]"
          : "border-fog/10 bg-night-raised/60 hover:border-fog/20",
      ].join(" ")}
    >
      <h3 className="font-display text-xl font-semibold text-fog">{name}</h3>
      <div className="mt-3 flex items-baseline gap-1.5">
        <span
          className={[
            "font-display text-4xl font-bold tracking-tight",
            featured ? "text-ember" : "text-fog",
          ].join(" ")}
        >
          {price}
        </span>
        <span className="font-mono text-xs text-fog-faint">/ month</span>
      </div>
      <p className="mt-2 text-sm text-fog-faint">{blurb}</p>
      <ul className="mt-5 space-y-2.5">
        {items.map((item) => (
          <li key={item} className="flex items-center gap-2.5 text-sm">
            <span className="h-1 w-1 rounded-full bg-ember/70" />
            {item}
          </li>
        ))}
      </ul>
    </div>
  );
}

function FooterColumn({
  title,
  links,
}: {
  title: string;
  links: { label: string; href: string; external?: boolean }[];
}) {
  return (
    <div>
      <div className="font-mono text-[11px] tracking-[0.2em] text-fog-faint uppercase">
        {title}
      </div>
      <ul className="mt-4 space-y-2.5">
        {links.map((link) => (
          <li key={link.label}>
            <a
              href={link.href}
              target={link.external ? "_blank" : undefined}
              rel={link.external ? "noopener noreferrer" : undefined}
              className="text-sm text-fog-dim transition-colors hover:text-fog"
            >
              {link.label}
            </a>
          </li>
        ))}
      </ul>
    </div>
  );
}

// Opt out of the Shell layout — Landing uses its own full-screen layout
Landing.layout = (page: React.ReactNode) => page;

export default Landing;
