import React from "react";
import { toast } from "sonner";
import { Badge } from "@/components/ui/Badge";
import { Button } from "@/components/ui/Button";
import { History, RotateCcw } from "lucide-react";

interface Change {
  path: string;
  before: unknown;
  after: unknown;
}

/**
 * Scrub to a previous seq, see everything that changed since, and restore
 * — the whole store or a single key. Rollback is a forward operation
 * server-side: it writes new ops, never rewrites history.
 */
export function TimeTravel({
  diffEndpoint,
  rollbackEndpoint,
  currentSeq,
  earliestSeq,
  onRolledBack,
}: {
  diffEndpoint: string;
  rollbackEndpoint: string;
  currentSeq: number;
  earliestSeq: number;
  onRolledBack: () => void;
}) {
  const [seq, setSeq] = React.useState(currentSeq);
  const [changes, setChanges] = React.useState<Change[] | null>([]);
  const [loading, setLoading] = React.useState(false);
  const [busy, setBusy] = React.useState(false);

  const scrubbable = currentSeq > earliestSeq;

  // Keep the scrubber pinned to "now" when new writes land while the
  // user isn't inspecting the past.
  React.useEffect(() => {
    setSeq((prev) => (prev >= currentSeq ? currentSeq : prev));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [currentSeq]);

  React.useEffect(() => {
    if (seq >= currentSeq) {
      setChanges([]);
      return;
    }
    setLoading(true);
    // Cancelled guard: a slow diff for an earlier scrub position must not
    // overwrite the result of a later one.
    let cancelled = false;
    const handle = window.setTimeout(async () => {
      const res = await fetch(`${diffEndpoint}?from_seq=${seq}`, {
        credentials: "same-origin",
        headers: { accept: "application/json" },
      }).catch(() => null);
      const body = res?.ok ? await res.json().catch(() => null) : null;
      if (cancelled) return;
      setChanges(body ? (body.changes as Change[]) : null);
      setLoading(false);
    }, 300);
    return () => {
      cancelled = true;
      window.clearTimeout(handle);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [seq, currentSeq]);

  async function rollback(path?: string) {
    const target = path ? `“${path}”` : "the whole store";
    if (!window.confirm(`Restore ${target} to how it was at seq ${seq}?`)) {
      return;
    }

    setBusy(true);
    const res = await fetch(rollbackEndpoint, {
      method: "POST",
      credentials: "same-origin",
      headers: {
        "content-type": "application/json",
        accept: "application/json",
        ...(csrfHeader() || {}),
      },
      body: JSON.stringify(path ? { to_seq: seq, path } : { to_seq: seq }),
    }).catch(() => null);
    const body = res ? await res.json().catch(() => null) : null;
    setBusy(false);

    if (body?.ok) {
      toast.success(
        body.ops_written === 0
          ? "Already matches that point in time"
          : `Restored — ${body.ops_written} ${body.ops_written === 1 ? "op" : "ops"} written`,
      );
      onRolledBack();
    } else {
      toast.error(body?.error === "beyond_retention"
        ? "That seq is outside the retention window."
        : "Rollback failed — please retry.");
    }
  }

  if (!scrubbable) {
    return (
      <div className="flex flex-col items-center justify-center rounded-lg border border-dashed p-12 text-center">
        <History className="w-10 h-10 text-muted-foreground mb-4" />
        <h3 className="text-lg font-medium text-foreground">
          Nothing to travel to yet
        </h3>
        <p className="text-sm text-muted-foreground mt-1">
          Once this store has more history, you can scrub back to any seq
          and restore it.
        </p>
      </div>
    );
  }

  return (
    <div className="space-y-4" id="time-travel">
      <div className="rounded-lg border p-4">
        <div className="flex items-center gap-4">
          <input
            id="time-travel-scrubber"
            type="range"
            min={earliestSeq}
            max={currentSeq}
            value={seq}
            onChange={(e) => setSeq(Number(e.target.value))}
            className="flex-1 accent-foreground"
          />
          <div className="flex items-center gap-1.5 text-sm">
            <span className="text-muted-foreground">seq</span>
            <input
              id="time-travel-seq"
              type="number"
              min={earliestSeq}
              max={currentSeq}
              value={seq}
              onChange={(e) =>
                setSeq(
                  Math.max(
                    earliestSeq,
                    Math.min(currentSeq, Number(e.target.value) || earliestSeq),
                  ),
                )
              }
              className="w-24 rounded-md border bg-background px-2 py-1 font-mono text-sm tabular-nums"
            />
            <span className="text-muted-foreground whitespace-nowrap">
              of {currentSeq}
            </span>
          </div>
        </div>
        <p className="text-xs text-muted-foreground mt-2">
          Rollback never rewrites history — it writes new ops that restore
          the old values, so every client syncs the restoration like any
          other change.
        </p>
      </div>

      {seq >= currentSeq ? (
        <p className="text-sm text-muted-foreground px-1">
          You&rsquo;re looking at now. Scrub back to compare.
        </p>
      ) : loading ? (
        <p className="text-sm text-muted-foreground px-1">Comparing…</p>
      ) : changes === null ? (
        <p className="text-sm text-destructive px-1">
          Couldn&rsquo;t load the diff — that seq may be compacted away.
        </p>
      ) : changes.length === 0 ? (
        <p className="text-sm text-muted-foreground px-1">
          Nothing has changed since seq {seq}.
        </p>
      ) : (
        <div className="rounded-lg border">
          <div className="flex items-center justify-between px-4 py-3 border-b">
            <p className="text-sm">
              <span className="font-medium">{changes.length}</span>{" "}
              {changes.length === 1 ? "path" : "paths"} changed since seq{" "}
              <span className="font-mono tabular-nums">{seq}</span>
            </p>
            <Button
              id="rollback-store"
              size="sm"
              variant="destructive"
              disabled={busy}
              onClick={() => void rollback()}
            >
              <RotateCcw className="w-3.5 h-3.5" />
              Roll back store to seq {seq}
            </Button>
          </div>
          <ul className="divide-y">
            {changes.map((change) => (
              <li
                key={change.path}
                className="flex items-center gap-3 px-4 py-2 text-xs font-mono"
              >
                <span className="truncate min-w-0 flex-shrink-0 max-w-[16rem]">
                  {change.path}
                </span>
                <ValueDelta before={change.before} after={change.after} />
                <Button
                  variant="ghost"
                  size="sm"
                  className="ml-auto shrink-0 h-6 text-xs"
                  disabled={busy}
                  onClick={() => void rollback(change.path)}
                  title={`Restore ${change.path} to its value at seq ${seq}`}
                >
                  <RotateCcw className="w-3 h-3" />
                  Restore
                </Button>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}

function ValueDelta({ before, after }: { before: unknown; after: unknown }) {
  return (
    <span className="flex items-center gap-2 min-w-0 text-muted-foreground">
      <ValueChip value={before} tone={before === null ? "absent" : "old"} />
      <span aria-hidden>→</span>
      <ValueChip value={after} tone={after === null ? "absent" : "new"} />
    </span>
  );
}

function ValueChip({
  value,
  tone,
}: {
  value: unknown;
  tone: "old" | "new" | "absent";
}) {
  if (value === null) {
    return (
      <Badge variant="outline" className="text-[10px] px-1.5 py-0 shrink-0">
        {tone === "absent" ? "absent" : "null"}
      </Badge>
    );
  }
  const text = JSON.stringify(value);
  return (
    <span
      className={[
        "truncate max-w-[14rem]",
        tone === "old" ? "line-through opacity-60" : "text-foreground",
      ].join(" ")}
      title={text}
    >
      {text.length > 60 ? text.slice(0, 60) + "…" : text}
    </span>
  );
}

function csrfHeader(): Record<string, string> | null {
  if (typeof document === "undefined") return null;
  const meta = document.querySelector('meta[name="csrf-token"]');
  const token = meta?.getAttribute("content");
  return token ? { "x-csrf-token": token } : null;
}
