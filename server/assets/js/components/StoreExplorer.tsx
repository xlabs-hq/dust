import React from "react";
import { Badge } from "@/components/ui/Badge";
import { Button } from "@/components/ui/Button";
import { Input } from "@/components/ui/Input";
import {
  Check,
  ChevronDown,
  ChevronRight,
  Copy,
  FileText,
  Folder,
  History,
  Pencil,
  Trash2,
} from "lucide-react";

export interface TreeEntry {
  path: string;
  value: unknown;
  type: string;
  revision: number;
}

export interface ChangeSignal {
  /** Rendered path that changed, or null for whole-store events. */
  path: string | null;
  op: string | null;
  /** Monotonic marker so identical paths still retrigger effects. */
  n: number;
}

interface HistoryOp {
  store_seq: number;
  op: string;
  path: string;
  value: unknown;
  device_id: string | null;
  inserted_at: string;
}

interface Level {
  /** Leaf entries directly at this level, sorted by path. */
  leaves: TreeEntry[];
  /** Branch child paths (have descendants), sorted. */
  branches: string[];
  leafCursor: string | null;
  prefixCursor: string | null;
  loading: boolean;
}

interface StoreExplorerProps {
  /** `/api/stores/:org/:store/entries` */
  entriesEndpoint: string;
  /** `/api/stores/:org/:store/log` */
  logEndpoint: string;
  /** Latest change notification (channel event or local write). */
  signal: ChangeSignal | null;
  onEdit: (entry: TreeEntry) => void;
  onDelete: (entry: TreeEntry) => void;
}

const PAGE_SIZE = 200;
const SEARCH_SCAN_LIMIT = 500;

/**
 * Two-pane live explorer over a store's entry tree. The left pane lazily
 * loads one level at a time (leaf entries via `pattern=base/*`, branch
 * children via `pattern=base/** select=prefixes`); the right pane
 * inspects the selected key with its recent history. Changed paths pulse
 * amber and are patched in place — no page reload.
 */
export function StoreExplorer({
  entriesEndpoint,
  logEndpoint,
  signal,
  onEdit,
  onDelete,
}: StoreExplorerProps) {
  const [levels, setLevels] = React.useState<Record<string, Level>>({});
  const [expanded, setExpanded] = React.useState<Set<string>>(new Set());
  const [selected, setSelected] = React.useState<TreeEntry | null>(null);
  const [history, setHistory] = React.useState<HistoryOp[] | null>(null);
  const [pulses, setPulses] = React.useState<Record<string, number>>({});
  const [query, setQuery] = React.useState("");
  const [results, setResults] = React.useState<{
    items: TreeEntry[];
    truncated: boolean;
  } | null>(null);

  const searchMode = query.trim() !== "";

  const fetchJson = React.useCallback(async (url: string) => {
    const res = await fetch(url, {
      credentials: "same-origin",
      headers: { accept: "application/json" },
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return res.json();
  }, []);

  const loadLevel = React.useCallback(
    async (base: string, append = false) => {
      setLevels((prev) => ({
        ...prev,
        [base]: {
          ...(prev[base] ?? emptyLevel()),
          loading: true,
        },
      }));

      const existing = append ? levelOrEmpty(levels, base) : emptyLevel();
      const leafPattern = base === "" ? "*" : `${base}/*`;
      const prefixPattern = base === "" ? "**" : `${base}/**`;

      const wantLeaves = !append || existing.leafCursor !== null;
      const wantPrefixes = !append || existing.prefixCursor !== null;

      const [leafPage, prefixPage] = await Promise.all([
        wantLeaves
          ? fetchJson(
              `${entriesEndpoint}?${params({
                pattern: leafPattern,
                limit: PAGE_SIZE,
                after: append ? existing.leafCursor : null,
              })}`,
            )
          : Promise.resolve(null),
        wantPrefixes
          ? fetchJson(
              `${entriesEndpoint}?${params({
                pattern: prefixPattern,
                select: "prefixes",
                limit: PAGE_SIZE,
                after: append ? existing.prefixCursor : null,
              })}`,
            )
          : Promise.resolve(null),
      ]).catch(() => [null, null]);

      setLevels((prev) => {
        const before = append ? levelOrEmpty(prev, base) : emptyLevel();
        const leaves = leafPage
          ? mergeLeaves(before.leaves, leafPage.items as TreeEntry[])
          : before.leaves;
        const leafPaths = new Set(leaves.map((e) => e.path));
        const prefixItems = prefixPage
          ? (prefixPage.items as string[]).filter((p) => !leafPaths.has(p))
          : [];
        const branches = Array.from(
          new Set([...before.branches, ...prefixItems]),
        ).sort();

        return {
          ...prev,
          [base]: {
            leaves,
            branches,
            leafCursor: leafPage ? (leafPage.next_cursor ?? null) : before.leafCursor,
            prefixCursor: prefixPage
              ? (prefixPage.next_cursor ?? null)
              : before.prefixCursor,
            loading: false,
          },
        };
      });
    },
    [entriesEndpoint, fetchJson, levels],
  );

  // Root loads once on mount.
  React.useEffect(() => {
    void loadLevel("");
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const loadHistory = React.useCallback(
    async (path: string) => {
      const data = await fetchJson(
        `${logEndpoint}?${params({ path, limit: 10 })}`,
      ).catch(() => null);
      setHistory(data ? (data.ops as HistoryOp[]) : null);
    },
    [fetchJson, logEndpoint],
  );

  function select(entry: TreeEntry) {
    setSelected(entry);
    setHistory(null);
    void loadHistory(entry.path);
  }

  // React to change notifications: pulse the key, patch the affected
  // level in place, refresh the inspector when it's the selected key.
  React.useEffect(() => {
    if (!signal) return;

    if (signal.path === null) {
      void loadLevel("");
      return;
    }

    const path = signal.path;
    setPulses((prev) => ({ ...prev, [path]: signal.n }));

    const parent = parentOf(path);
    const target = deepestLoadedAncestorLevel(levels, parent);
    void loadLevel(target);

    if (selected?.path === path) {
      void (async () => {
        const entry = (await fetchJson(
          `${entriesEndpoint}/${encodePath(path)}`,
        ).catch(() => null)) as TreeEntry | null;
        setSelected(entry);
        void loadHistory(path);
      })();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [signal]);

  // Search: glob characters run server-side (whole-segment wildcards:
  // posts/*, posts/**); plain text is a substring filter over the first
  // SEARCH_SCAN_LIMIT paths, which matches what people expect to type.
  React.useEffect(() => {
    if (!searchMode) {
      setResults(null);
      return;
    }
    const q = normalizeQuery(query);
    const handle = window.setTimeout(async () => {
      if (/[*]/.test(q)) {
        const page = await fetchJson(
          `${entriesEndpoint}?${params({ pattern: q, limit: 100 })}`,
        ).catch(() => null);
        setResults({
          items: (page?.items ?? []) as TreeEntry[],
          truncated: page?.next_cursor != null,
        });
      } else {
        const page = await fetchJson(
          `${entriesEndpoint}?${params({ pattern: "**", limit: SEARCH_SCAN_LIMIT })}`,
        ).catch(() => null);
        const needle = q.toLowerCase();
        const items = ((page?.items ?? []) as TreeEntry[]).filter((entry) =>
          entry.path.toLowerCase().includes(needle),
        );
        setResults({ items, truncated: page?.next_cursor != null });
      }
    }, 250);
    return () => window.clearTimeout(handle);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [query]);

  function toggleBranch(path: string) {
    setExpanded((prev) => {
      const next = new Set(prev);
      if (next.has(path)) {
        next.delete(path);
      } else {
        next.add(path);
        if (!levels[path]) void loadLevel(path);
      }
      return next;
    });
  }

  return (
    <div
      id="store-explorer"
      className="grid grid-cols-1 lg:grid-cols-[minmax(280px,1fr)_2fr] rounded-lg border overflow-hidden"
    >
      {/* Tree pane */}
      <div className="border-b lg:border-b-0 lg:border-r flex flex-col min-h-[24rem] max-h-[36rem]">
        <div className="p-2 border-b">
          <Input
            id="explorer-search"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Search paths — posts/**, users/*/email"
            className="h-8 font-mono text-xs"
          />
        </div>
        <div className="flex-1 overflow-y-auto py-1" id="explorer-tree">
          {searchMode ? (
            <SearchResults
              results={results}
              selected={selected?.path ?? null}
              pulses={pulses}
              onSelect={select}
            />
          ) : (
            <TreeLevel
              base=""
              depth={0}
              levels={levels}
              expanded={expanded}
              selected={selected?.path ?? null}
              pulses={pulses}
              onToggle={toggleBranch}
              onSelect={select}
              onLoadMore={(base) => void loadLevel(base, true)}
            />
          )}
        </div>
      </div>

      {/* Inspector pane */}
      <div className="min-h-[24rem] max-h-[36rem] overflow-y-auto">
        {selected ? (
          <Inspector
            entry={selected}
            history={history}
            pulseKey={pulses[selected.path]}
            onEdit={() => onEdit(selected)}
            onDelete={() => onDelete(selected)}
          />
        ) : (
          <div className="h-full flex flex-col items-center justify-center p-12 text-center">
            <FileText className="w-8 h-8 text-muted-foreground mb-3" />
            <p className="text-sm text-muted-foreground">
              Select a key to inspect its value and history.
            </p>
          </div>
        )}
      </div>
    </div>
  );
}

function TreeLevel({
  base,
  depth,
  levels,
  expanded,
  selected,
  pulses,
  onToggle,
  onSelect,
  onLoadMore,
}: {
  base: string;
  depth: number;
  levels: Record<string, Level>;
  expanded: Set<string>;
  selected: string | null;
  pulses: Record<string, number>;
  onToggle: (path: string) => void;
  onSelect: (entry: TreeEntry) => void;
  onLoadMore: (base: string) => void;
}) {
  const level = levels[base];
  if (!level) {
    return <TreeNote depth={depth} text="Loading..." />;
  }

  const hasMore = level.leafCursor !== null || level.prefixCursor !== null;
  const empty =
    !level.loading && level.leaves.length === 0 && level.branches.length === 0;

  return (
    <>
      {level.branches.map((branch) => (
        <React.Fragment key={branch}>
          <TreeRow
            depth={depth}
            pulseKey={pulses[branch]}
            active={false}
            onClick={() => onToggle(branch)}
          >
            {expanded.has(branch) ? (
              <ChevronDown className="w-3.5 h-3.5 shrink-0 text-muted-foreground" />
            ) : (
              <ChevronRight className="w-3.5 h-3.5 shrink-0 text-muted-foreground" />
            )}
            <Folder className="w-3.5 h-3.5 shrink-0 text-muted-foreground" />
            <span className="truncate">{segmentName(branch)}</span>
          </TreeRow>
          {expanded.has(branch) && (
            <TreeLevel
              base={branch}
              depth={depth + 1}
              levels={levels}
              expanded={expanded}
              selected={selected}
              pulses={pulses}
              onToggle={onToggle}
              onSelect={onSelect}
              onLoadMore={onLoadMore}
            />
          )}
        </React.Fragment>
      ))}
      {level.leaves.map((entry) => (
        <TreeRow
          key={entry.path}
          depth={depth}
          pulseKey={pulses[entry.path]}
          active={selected === entry.path}
          onClick={() => onSelect(entry)}
        >
          <span className="w-3.5 shrink-0" />
          <span className="truncate">{segmentName(entry.path)}</span>
          <span className="ml-auto pl-3 text-[11px] text-muted-foreground truncate max-w-[10rem]">
            {previewValue(entry.value)}
          </span>
        </TreeRow>
      ))}
      {empty && <TreeNote depth={depth} text="No keys here yet." />}
      {level.loading && level.leaves.length === 0 && level.branches.length === 0 && (
        <TreeNote depth={depth} text="Loading..." />
      )}
      {hasMore && (
        <button
          type="button"
          className="w-full text-left px-3 py-1 text-xs text-primary hover:underline"
          style={{ paddingLeft: `${depth * 16 + 12}px` }}
          onClick={() => onLoadMore(base)}
        >
          Load more…
        </button>
      )}
    </>
  );
}

function SearchResults({
  results,
  selected,
  pulses,
  onSelect,
}: {
  results: { items: TreeEntry[]; truncated: boolean } | null;
  selected: string | null;
  pulses: Record<string, number>;
  onSelect: (entry: TreeEntry) => void;
}) {
  if (!results) return <TreeNote depth={0} text="Searching..." />;
  if (results.items.length === 0) {
    return <TreeNote depth={0} text="No matching keys." />;
  }
  return (
    <>
      {results.truncated && (
        <TreeNote
          depth={0}
          text={`Large store — searched the first ${SEARCH_SCAN_LIMIT} keys. Use a glob (posts/**) to narrow.`}
        />
      )}
      {results.items.map((entry) => (
        <TreeRow
          key={entry.path}
          depth={0}
          pulseKey={pulses[entry.path]}
          active={selected === entry.path}
          onClick={() => onSelect(entry)}
        >
          <span className="truncate">{entry.path}</span>
          <span className="ml-auto pl-3 text-[11px] text-muted-foreground truncate max-w-[10rem]">
            {previewValue(entry.value)}
          </span>
        </TreeRow>
      ))}
    </>
  );
}

function TreeRow({
  depth,
  active,
  pulseKey,
  onClick,
  children,
}: {
  depth: number;
  active: boolean;
  pulseKey: number | undefined;
  onClick: () => void;
  children: React.ReactNode;
}) {
  return (
    <button
      type="button"
      key={pulseKey ?? "static"}
      onClick={onClick}
      className={[
        "w-full flex items-center gap-1.5 px-3 py-1 text-left font-mono text-xs",
        "hover:bg-muted/60",
        active ? "bg-muted" : "",
        pulseKey !== undefined ? "animate-entry-pulse" : "",
      ].join(" ")}
      style={{ paddingLeft: `${depth * 16 + 12}px` }}
    >
      {children}
    </button>
  );
}

function TreeNote({ depth, text }: { depth: number; text: string }) {
  return (
    <div
      className="px-3 py-1 text-xs text-muted-foreground"
      style={{ paddingLeft: `${depth * 16 + 12}px` }}
    >
      {text}
    </div>
  );
}

function Inspector({
  entry,
  history,
  pulseKey,
  onEdit,
  onDelete,
}: {
  entry: TreeEntry;
  history: HistoryOp[] | null;
  pulseKey: number | undefined;
  onEdit: () => void;
  onDelete: () => void;
}) {
  const [copied, setCopied] = React.useState(false);

  async function copyPath() {
    await navigator.clipboard.writeText(entry.path).catch(() => undefined);
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1500);
  }

  return (
    <div className="p-4 space-y-4" id="explorer-inspector">
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <div className="flex items-center gap-1.5">
            <h3 className="font-mono text-sm font-medium break-all">
              {entry.path}
            </h3>
            <Button
              variant="ghost"
              size="icon"
              className="h-6 w-6 shrink-0"
              aria-label="Copy path"
              onClick={() => void copyPath()}
            >
              {copied ? (
                <Check className="w-3.5 h-3.5 text-green-600" />
              ) : (
                <Copy className="w-3.5 h-3.5" />
              )}
            </Button>
          </div>
          <div className="flex items-center gap-2 mt-1.5">
            <Badge variant="outline">{entry.type}</Badge>
            <span className="text-xs text-muted-foreground tabular-nums">
              rev {entry.revision}
            </span>
          </div>
        </div>
        <div className="flex gap-1 shrink-0">
          <Button variant="ghost" size="icon" aria-label={`Edit ${entry.path}`} onClick={onEdit}>
            <Pencil className="w-4 h-4" />
          </Button>
          <Button
            variant="ghost"
            size="icon"
            aria-label={`Delete ${entry.path}`}
            onClick={onDelete}
          >
            <Trash2 className="w-4 h-4 text-destructive" />
          </Button>
        </div>
      </div>

      <pre
        key={pulseKey ?? "static"}
        className={[
          "rounded-md border bg-muted/40 p-3 font-mono text-xs overflow-x-auto",
          pulseKey !== undefined ? "animate-entry-pulse" : "",
        ].join(" ")}
      >
        {JSON.stringify(entry.value, null, 2)}
      </pre>

      <div>
        <div className="flex items-center gap-1.5 text-xs font-medium text-muted-foreground mb-2">
          <History className="w-3.5 h-3.5" />
          Recent changes
        </div>
        {history === null ? (
          <p className="text-xs text-muted-foreground">Loading…</p>
        ) : history.length === 0 ? (
          <p className="text-xs text-muted-foreground">No history recorded.</p>
        ) : (
          <ul className="space-y-1">
            {history.map((op) => (
              <li
                key={op.store_seq}
                className="flex items-center gap-2 text-xs font-mono"
              >
                <span className="tabular-nums text-muted-foreground w-12 text-right">
                  {op.store_seq}
                </span>
                <Badge
                  variant={op.op === "delete" ? "destructive" : "outline"}
                  className="text-[10px] px-1.5 py-0"
                >
                  {op.op}
                </Badge>
                <span className="text-muted-foreground truncate">
                  {op.device_id ? op.device_id.slice(0, 8) : "--"}
                </span>
                <span className="ml-auto text-muted-foreground whitespace-nowrap">
                  {formatTime(op.inserted_at)}
                </span>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}

// -- helpers ---------------------------------------------------------------

function emptyLevel(): Level {
  return {
    leaves: [],
    branches: [],
    leafCursor: null,
    prefixCursor: null,
    loading: false,
  };
}

function levelOrEmpty(levels: Record<string, Level>, base: string): Level {
  return levels[base] ?? emptyLevel();
}

function mergeLeaves(existing: TreeEntry[], incoming: TreeEntry[]): TreeEntry[] {
  const byPath = new Map(existing.map((e) => [e.path, e]));
  for (const entry of incoming) byPath.set(entry.path, entry);
  return Array.from(byPath.values()).sort((a, b) => a.path.localeCompare(b.path));
}

function params(values: Record<string, string | number | null>): string {
  const search = new URLSearchParams();
  for (const [key, value] of Object.entries(values)) {
    if (value !== null && value !== "") search.set(key, String(value));
  }
  return search.toString();
}

/** URL-encode each segment, keeping literal "/" separators. */
function encodePath(path: string): string {
  return path.split("/").map(encodeURIComponent).join("/");
}

/** Rendered paths escape "/" inside segments, so splitting is safe. */
function parentOf(path: string): string {
  const idx = path.lastIndexOf("/");
  return idx === -1 ? "" : path.slice(0, idx);
}

/** Last segment, unescaped for display (~1 → /, ~0 → ~). */
function segmentName(path: string): string {
  const idx = path.lastIndexOf("/");
  const segment = idx === -1 ? path : path.slice(idx + 1);
  return segment.replace(/~1/g, "/").replace(/~0/g, "~");
}

/**
 * Walk up from `base` to the closest level we've already loaded so a
 * change under an unloaded branch refreshes the right visible level.
 */
function deepestLoadedAncestorLevel(
  levels: Record<string, Level>,
  base: string,
): string {
  let current = base;
  while (current !== "" && !levels[current]) {
    current = parentOf(current);
  }
  return current;
}

function normalizeQuery(query: string): string {
  return query.trim().replace(/\/+$/, "");
}

function previewValue(value: unknown): string {
  const str = JSON.stringify(value);
  if (str === undefined) return "";
  return str.length > 40 ? str.slice(0, 40) + "…" : str;
}

function formatTime(iso: string): string {
  return new Date(iso).toLocaleString("en-US", {
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  });
}
