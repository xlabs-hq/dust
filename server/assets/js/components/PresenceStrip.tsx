import React from "react";
import { Check, Cpu, Globe, Pencil } from "lucide-react";

export interface PresenceClient {
  key: string;
  kind: "device" | "web";
  device_id: string | null;
  name: string | null;
  connected_at: number;
}

/**
 * Who's connected to this store right now. Devices (SDK/CLI clients) are
 * renameable inline; web viewers show as read-only chips.
 */
export function PresenceStrip({
  clients,
  orgSlug,
  onRenamed,
}: {
  clients: PresenceClient[];
  orgSlug: string;
  onRenamed: (deviceId: string, name: string) => void;
}) {
  if (clients.length === 0) return null;

  return (
    <div id="presence-strip" className="flex flex-wrap items-center gap-1.5">
      <span className="relative flex h-2 w-2 mr-0.5">
        <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-green-500 opacity-60" />
        <span className="relative inline-flex rounded-full h-2 w-2 bg-green-500" />
      </span>
      <span className="text-xs text-muted-foreground mr-1">
        {clients.length} connected
      </span>
      {clients.map((client) =>
        client.kind === "device" ? (
          <DeviceChip
            key={client.key}
            client={client}
            orgSlug={orgSlug}
            onRenamed={onRenamed}
          />
        ) : (
          <span
            key={client.key}
            className="inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-xs text-muted-foreground"
            title="Viewing in the browser"
          >
            <Globe className="w-3 h-3" />
            {client.name || "viewer"}
          </span>
        ),
      )}
    </div>
  );
}

function DeviceChip({
  client,
  orgSlug,
  onRenamed,
}: {
  client: PresenceClient;
  orgSlug: string;
  onRenamed: (deviceId: string, name: string) => void;
}) {
  const [editing, setEditing] = React.useState(false);
  const [draft, setDraft] = React.useState(client.name || "");
  const [saving, setSaving] = React.useState(false);
  const label = client.name || shortId(client.device_id);

  async function save(e: React.FormEvent) {
    e.preventDefault();
    if (!client.device_id || !draft.trim()) return;
    setSaving(true);

    const res = await fetch(
      `/${orgSlug}/devices/${encodeURIComponent(client.device_id)}`,
      {
        method: "PATCH",
        credentials: "same-origin",
        headers: {
          "content-type": "application/json",
          accept: "application/json",
          ...(csrfHeader() || {}),
        },
        body: JSON.stringify({ name: draft.trim() }),
      },
    ).catch(() => null);

    setSaving(false);
    if (res?.ok) {
      onRenamed(client.device_id, draft.trim());
      setEditing(false);
    }
  }

  if (editing) {
    return (
      <form
        onSubmit={(e) => void save(e)}
        className="inline-flex items-center gap-1 rounded-full border px-2 py-0.5"
      >
        <Cpu className="w-3 h-3 text-muted-foreground" />
        <input
          autoFocus
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          onKeyDown={(e) => e.key === "Escape" && setEditing(false)}
          placeholder="Name this device"
          className="w-28 bg-transparent text-xs outline-none"
          disabled={saving}
        />
        <button
          type="submit"
          disabled={saving || !draft.trim()}
          aria-label="Save device name"
          className="text-muted-foreground hover:text-foreground disabled:opacity-40"
        >
          <Check className="w-3 h-3" />
        </button>
      </form>
    );
  }

  return (
    <span
      className="group inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-xs"
      title={client.device_id || undefined}
    >
      <Cpu className="w-3 h-3 text-muted-foreground" />
      <span className={client.name ? "" : "font-mono text-muted-foreground"}>
        {label}
      </span>
      <button
        type="button"
        onClick={() => {
          setDraft(client.name || "");
          setEditing(true);
        }}
        aria-label={`Rename device ${label}`}
        className="opacity-0 group-hover:opacity-100 text-muted-foreground hover:text-foreground transition-opacity"
      >
        <Pencil className="w-3 h-3" />
      </button>
    </span>
  );
}

function shortId(id: string | null): string {
  return id ? id.slice(0, 8) : "device";
}

function csrfHeader(): Record<string, string> | null {
  if (typeof document === "undefined") return null;
  const meta = document.querySelector('meta[name="csrf-token"]');
  const token = meta?.getAttribute("content");
  return token ? { "x-csrf-token": token } : null;
}
