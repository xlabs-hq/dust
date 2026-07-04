import React, { useState } from "react";

type Line = { text: string; kind?: "comment" };

const SAMPLES: {
  key: string;
  label: string;
  soon?: boolean;
  lines: Line[];
}[] = [
  {
    key: "elixir",
    label: "Elixir",
    lines: [
      { text: "# Write — returns immediately, syncs in the background", kind: "comment" },
      { text: `MyApp.Dust.put("james/blog", "posts/hello", %{title: "Hello, world"})` },
      { text: "" },
      { text: "# Read — straight from the local cache, no network", kind: "comment" },
      { text: `{:ok, post} = MyApp.Dust.get("james/blog", "posts/hello")` },
      { text: "" },
      { text: "# React — fires on every matching change, from anywhere", kind: "comment" },
      { text: `MyApp.Dust.on("james/blog", "posts/*", fn event ->` },
      { text: "  Blog.rebuild(event.path, event.value)" },
      { text: "end)" },
    ],
  },
  {
    key: "typescript",
    label: "TypeScript",
    lines: [
      { text: "// Write — returns immediately, syncs in the background", kind: "comment" },
      { text: `await dust.put("james/blog", "posts/hello", { title: "Hello, world" })` },
      { text: "" },
      { text: "// Read — straight from the local cache, no network", kind: "comment" },
      { text: `const post = await dust.get("james/blog", "posts/hello")` },
      { text: "" },
      { text: "// React — fires on every matching change, from anywhere", kind: "comment" },
      { text: `dust.on("james/blog", "posts/*", (event) => {` },
      { text: "  rebuild(event.path, event.value)" },
      { text: "})" },
    ],
  },
  {
    key: "cli",
    label: "CLI",
    lines: [
      { text: "# Write", kind: "comment" },
      { text: `dust put james/blog posts/hello '{"title": "Hello, world"}'` },
      { text: "" },
      { text: "# Read", kind: "comment" },
      { text: "dust get james/blog posts/hello" },
      { text: "" },
      { text: "# React — streams matching changes as JSON lines", kind: "comment" },
      { text: `dust watch james/blog "posts/*"` },
    ],
  },
  { key: "ruby", label: "Ruby", soon: true, lines: [] },
  { key: "python", label: "Python", soon: true, lines: [] },
];

export function CodeTabs() {
  const [active, setActive] = useState("elixir");
  const sample = SAMPLES.find((s) => s.key === active) ?? SAMPLES[0];

  return (
    <div className="overflow-hidden rounded-xl border border-fog/10 bg-night-deep/90">
      <div className="flex items-center gap-1 overflow-x-auto border-b border-fog/10 px-2 pt-2">
        {SAMPLES.map((s) =>
          s.soon ? (
            <span
              key={s.key}
              className="flex items-center gap-1.5 rounded-t-md px-3 py-2 font-mono text-xs text-fog-faint/60"
            >
              {s.label}
              <span className="rounded-full border border-fog/10 px-1.5 py-px text-[10px] tracking-wide">
                soon
              </span>
            </span>
          ) : (
            <button
              key={s.key}
              type="button"
              onClick={() => setActive(s.key)}
              className={[
                "rounded-t-md px-3 py-2 font-mono text-xs transition-colors",
                active === s.key
                  ? "bg-fog/8 text-fog"
                  : "text-fog-faint hover:text-fog-dim",
              ].join(" ")}
            >
              {s.label}
            </button>
          ),
        )}
      </div>
      <pre className="overflow-x-auto px-4 py-5 font-mono text-[13px] leading-relaxed sm:px-6">
        <code>
          {sample.lines.map((line, i) => (
            <div
              key={i}
              className={line.kind === "comment" ? "text-fog-faint" : "text-fog-dim"}
            >
              {line.text || " "}
            </div>
          ))}
        </code>
      </pre>
    </div>
  );
}
