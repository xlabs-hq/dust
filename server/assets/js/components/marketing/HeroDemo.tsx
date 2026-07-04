import React, { useEffect, useRef, useState } from "react";

const COMMAND = `dust put james/blog posts/hello '{"title": "Hello, world"}'`;

// One loop of the story: type the command, sync it, light up each surface.
type Phase = "typing" | "synced" | "blog" | "worker" | "claude" | "hold";

const PHASE_AFTER_TYPING: [Phase, number][] = [
  ["synced", 450],
  ["blog", 700],
  ["worker", 650],
  ["claude", 750],
  ["hold", 4200],
];

const PHASE_RANK: Record<Phase, number> = {
  typing: 0,
  synced: 1,
  blog: 2,
  worker: 3,
  claude: 4,
  hold: 5,
};

function reached(phase: Phase, target: Phase) {
  return PHASE_RANK[phase] >= PHASE_RANK[target];
}

/**
 * The pitch, performed: one `dust put` in a terminal, then a blog card,
 * a worker log, and a Claude chat light up in sequence. Scripted theater —
 * but it shows exactly what the product does.
 */
export function HeroDemo() {
  const [typed, setTyped] = useState(0);
  const [phase, setPhase] = useState<Phase>("typing");
  const timers = useRef<number[]>([]);

  useEffect(() => {
    const reducedMotion = window.matchMedia(
      "(prefers-reduced-motion: reduce)",
    ).matches;
    if (reducedMotion) {
      setTyped(COMMAND.length);
      setPhase("hold");
      return;
    }

    let cancelled = false;
    const later = (fn: () => void, ms: number) => {
      timers.current.push(window.setTimeout(fn, ms));
    };

    const runLoop = () => {
      if (cancelled) return;
      setTyped(0);
      setPhase("typing");

      let i = 0;
      const typeNext = () => {
        if (cancelled) return;
        i += 1 + Math.round(Math.random());
        setTyped(Math.min(i, COMMAND.length));
        if (i < COMMAND.length) {
          later(typeNext, 24 + Math.random() * 40);
        } else {
          let delay = 0;
          for (const [next, ms] of PHASE_AFTER_TYPING) {
            delay += ms;
            later(() => setPhase(next), delay);
          }
          later(runLoop, delay + 600);
        }
      };
      later(typeNext, 900);
    };

    runLoop();
    return () => {
      cancelled = true;
      timers.current.forEach(clearTimeout);
      timers.current = [];
    };
  }, []);

  return (
    <div className="grid gap-4 lg:grid-cols-[1.15fr_1fr] lg:gap-6">
      {/* Terminal */}
      <div className="rounded-xl border border-fog/10 bg-night-deep/90 shadow-[0_0_60px_-20px_rgba(255,199,115,0.15)]">
        <div className="flex items-center gap-1.5 border-b border-fog/10 px-4 py-3">
          <span className="h-2.5 w-2.5 rounded-full bg-fog/15" />
          <span className="h-2.5 w-2.5 rounded-full bg-fog/15" />
          <span className="h-2.5 w-2.5 rounded-full bg-fog/15" />
          <span className="ml-3 font-mono text-xs text-fog-faint">
            your laptop
          </span>
        </div>
        <div className="min-h-40 px-4 py-4 font-mono text-[13px] leading-relaxed sm:px-5">
          <div className="break-all">
            <span className="text-ember">$ </span>
            <span className="text-fog">{COMMAND.slice(0, typed)}</span>
            {phase === "typing" && (
              <span className="ml-px inline-block h-4 w-2 translate-y-0.5 animate-caret bg-fog/80" />
            )}
          </div>
          {reached(phase, "synced") && (
            <div className="mt-2 animate-arrive text-fog-faint">
              <span className="text-ember">✓</span> posts/hello · seq 42 ·
              synced
            </div>
          )}
        </div>
      </div>

      {/* Surfaces */}
      <div className="flex flex-col gap-3">
        <Surface label="your blog" active={reached(phase, "blog")}>
          <div className="flex items-center gap-1.5 pb-2">
            <span className="h-1.5 w-1.5 rounded-full bg-fog/15" />
            <span className="h-1.5 w-1.5 rounded-full bg-fog/15" />
            <span className="h-2.5 flex-1 rounded-sm bg-fog/8" />
          </div>
          <div className="font-display text-sm font-semibold text-fog">
            Hello, world
          </div>
          <div className="text-xs text-fog-faint">published just now</div>
        </Surface>

        <Surface label="your worker" active={reached(phase, "worker")}>
          <div className="font-mono text-xs leading-relaxed text-fog-dim">
            <span className="text-fog-faint">14:02:41</span> posts/hello
            changed <span className="text-ember">→</span> rebuilding index
          </div>
        </Surface>

        <Surface label="Claude" active={reached(phase, "claude")}>
          <div className="rounded-lg rounded-tl-sm bg-fog/8 px-3 py-2 text-xs leading-relaxed text-fog-dim">
            A new post just appeared — &ldquo;Hello, world&rdquo;. Want me to
            draft the announcement?
          </div>
        </Surface>
      </div>
    </div>
  );
}

function Surface({
  label,
  active,
  children,
}: {
  label: string;
  active: boolean;
  children: React.ReactNode;
}) {
  return (
    <div
      className={[
        "flex-1 rounded-xl border px-4 py-3 transition-all duration-500",
        active
          ? "border-ember/25 bg-night-raised opacity-100 shadow-[0_0_40px_-16px_rgba(255,199,115,0.25)]"
          : "border-fog/10 bg-night-raised/50 opacity-70",
      ].join(" ")}
    >
      <div className="flex items-center justify-between pb-1.5">
        <span className="font-mono text-[11px] tracking-wide text-fog-faint uppercase">
          {label}
        </span>
        <span
          className={[
            "h-1.5 w-1.5 rounded-full transition-all duration-500",
            active ? "bg-ember shadow-[0_0_8px_rgba(255,199,115,0.8)]" : "bg-fog/15",
          ].join(" ")}
        />
      </div>
      <div
        className={[
          "transition-opacity duration-500",
          active ? "opacity-100" : "opacity-0",
        ].join(" ")}
      >
        {children}
      </div>
    </div>
  );
}
