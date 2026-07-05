import React from "react";
import { router } from "@inertiajs/react";
import { toast } from "sonner";
import {
  Copy,
  Database,
  Home,
  Key,
  Plus,
  Search,
  Settings,
} from "lucide-react";

interface Command {
  id: string;
  label: string;
  hint?: string;
  icon: React.ReactNode;
  keywords: string;
  run: () => void;
}

/**
 * ⌘K palette: jump anywhere, create things, copy a CLI write command for
 * any store. Hand-rolled (input + filtered list + arrow-key nav) so it
 * stays dependency-free.
 */
export function CommandPalette({ orgSlug }: { orgSlug: string }) {
  const [open, setOpen] = React.useState(false);
  const [query, setQuery] = React.useState("");
  const [cursor, setCursor] = React.useState(0);
  const [stores, setStores] = React.useState<string[] | null>(null);
  const listRef = React.useRef<HTMLUListElement>(null);

  React.useEffect(() => {
    function onKeyDown(e: KeyboardEvent) {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        setOpen((prev) => !prev);
      }
      if (e.key === "Escape") setOpen(false);
    }
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  // Load the org's stores once per open so store jumps are searchable.
  React.useEffect(() => {
    if (!open) {
      setQuery("");
      setCursor(0);
      return;
    }
    if (stores !== null) return;
    void (async () => {
      const res = await fetch("/api/stores", {
        credentials: "same-origin",
        headers: { accept: "application/json" },
      }).catch(() => null);
      const body = res?.ok ? await res.json().catch(() => null) : null;
      const names = (body?.stores ?? body?.items ?? [])
        .map((s: { name?: string }) => s.name)
        .filter(Boolean);
      setStores(names);
    })();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open]);

  const commands = React.useMemo<Command[]>(() => {
    const go = (href: string) => () => {
      setOpen(false);
      router.visit(href);
    };

    const base: Command[] = [
      {
        id: "nav-dashboard",
        label: "Dashboard",
        icon: <Home className="w-4 h-4" />,
        keywords: "dashboard home overview",
        run: go(`/${orgSlug}`),
      },
      {
        id: "nav-stores",
        label: "Stores",
        icon: <Database className="w-4 h-4" />,
        keywords: "stores list data",
        run: go(`/${orgSlug}/stores`),
      },
      {
        id: "nav-tokens",
        label: "Tokens",
        icon: <Key className="w-4 h-4" />,
        keywords: "tokens api keys",
        run: go(`/${orgSlug}/tokens`),
      },
      {
        id: "nav-settings",
        label: "Settings",
        icon: <Settings className="w-4 h-4" />,
        keywords: "settings billing members organization",
        run: go(`/${orgSlug}/settings`),
      },
      {
        id: "new-store",
        label: "New store",
        icon: <Plus className="w-4 h-4" />,
        keywords: "new create store",
        run: go(`/${orgSlug}/stores/new`),
      },
      {
        id: "new-token",
        label: "New token",
        icon: <Plus className="w-4 h-4" />,
        keywords: "new create token key",
        run: go(`/${orgSlug}/tokens/new`),
      },
    ];

    const storeCommands = (stores ?? []).flatMap((name) => [
      {
        id: `store-${name}`,
        label: name,
        hint: "open store",
        icon: <Database className="w-4 h-4" />,
        keywords: `store open ${name}`,
        run: go(`/${orgSlug}/stores/${name}`),
      },
      {
        id: `copy-put-${name}`,
        label: `Copy CLI write for ${name}`,
        hint: "dust put",
        icon: <Copy className="w-4 h-4" />,
        keywords: `copy cli put dust ${name}`,
        run: () => {
          void navigator.clipboard
            .writeText(`dust put ${orgSlug}/${name} <path> '<json>'`)
            .then(() => toast.success("CLI command copied"))
            .catch(() => undefined);
          setOpen(false);
        },
      },
    ]);

    return [...base, ...storeCommands];
  }, [orgSlug, stores]);

  const matches = React.useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return commands.slice(0, 8);
    return commands
      .filter((c) => c.keywords.toLowerCase().includes(q) || c.label.toLowerCase().includes(q))
      .slice(0, 10);
  }, [commands, query]);

  React.useEffect(() => {
    setCursor(0);
  }, [query]);

  function onInputKeyDown(e: React.KeyboardEvent) {
    if (e.key === "ArrowDown") {
      e.preventDefault();
      setCursor((c) => Math.min(c + 1, matches.length - 1));
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      setCursor((c) => Math.max(c - 1, 0));
    } else if (e.key === "Enter" && matches[cursor]) {
      e.preventDefault();
      matches[cursor].run();
    }
  }

  React.useEffect(() => {
    listRef.current
      ?.querySelector(`[data-index="${cursor}"]`)
      ?.scrollIntoView({ block: "nearest" });
  }, [cursor]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 bg-black/40 flex items-start justify-center pt-[18vh]"
      onMouseDown={() => setOpen(false)}
    >
      <div
        id="command-palette"
        className="w-full max-w-lg rounded-xl border bg-background shadow-2xl overflow-hidden"
        onMouseDown={(e) => e.stopPropagation()}
      >
        <div className="flex items-center gap-2 border-b px-3">
          <Search className="w-4 h-4 text-muted-foreground shrink-0" />
          <input
            autoFocus
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={onInputKeyDown}
            placeholder="Jump to a store, create, copy a CLI command…"
            className="w-full bg-transparent py-3 text-sm outline-none"
          />
          <kbd className="rounded border px-1.5 py-0.5 text-[10px] text-muted-foreground">
            esc
          </kbd>
        </div>
        <ul ref={listRef} className="max-h-72 overflow-y-auto py-1.5">
          {matches.length === 0 && (
            <li className="px-3 py-6 text-center text-sm text-muted-foreground">
              Nothing matches.
            </li>
          )}
          {matches.map((command, index) => (
            <li key={command.id} data-index={index}>
              <button
                type="button"
                onClick={command.run}
                onMouseEnter={() => setCursor(index)}
                className={[
                  "flex w-full items-center gap-2.5 px-3 py-2 text-left text-sm",
                  index === cursor ? "bg-muted" : "",
                ].join(" ")}
              >
                <span className="text-muted-foreground">{command.icon}</span>
                <span className="truncate">{command.label}</span>
                {command.hint && (
                  <span className="ml-auto text-xs text-muted-foreground">
                    {command.hint}
                  </span>
                )}
              </button>
            </li>
          ))}
        </ul>
      </div>
    </div>
  );
}
