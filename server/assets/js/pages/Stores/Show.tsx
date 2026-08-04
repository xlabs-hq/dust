import React from "react";
import { Head, Link, router, usePage } from "@inertiajs/react";
import { toast } from "sonner";
import { useChannel, useChannelEvent } from "@/lib/use-channel";
import { Badge } from "@/components/ui/Badge";
import { Button } from "@/components/ui/Button";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/Table";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/Tabs";
import GettingStartedSnippets from "@/components/GettingStartedSnippets";
import { EntryEditor } from "@/components/EntryEditor";
import {
  StoreExplorer,
  type ChangeSignal,
  type TreeEntry,
} from "@/components/StoreExplorer";
import {
  PresenceStrip,
  type PresenceClient,
} from "@/components/PresenceStrip";
import { TimeTravel } from "@/components/TimeTravel";
import type { SharedProps } from "@/types";
import {
  ArrowLeft,
  Download,
  FileText,
  History,
  Plus,
  ScrollText,
  Trash2,
  Webhook,
} from "lucide-react";

interface Op {
  store_seq: number;
  op: string;
  path: string;
  value: unknown;
  device_id: string;
  inserted_at: string;
}

interface Store {
  id: string;
  name: string;
  full_name: string;
  status: string;
  inserted_at: string;
  expires_at: string | null;
  entry_count: number;
}

interface StoreShowProps extends SharedProps {
  store: Store;
  ops: Op[];
  current_seq: number;
  earliest_seq: number;
}

interface ChangedPayload {
  path?: string | null;
  op?: string | null;
  store_seq?: number | null;
}

export default function StoreShow() {
  const {
    store,
    ops,
    current_seq,
    earliest_seq,
    current_organization,
    socket_token,
  } = usePage<StoreShowProps>().props;
  const orgSlug = current_organization?.slug || "";
  const entriesEndpoint = `/api/stores/${orgSlug}/${store.name}/entries`;
  const logEndpoint = `/api/stores/${orgSlug}/${store.name}/log`;
  const diffEndpoint = `/api/stores/${orgSlug}/${store.name}/diff`;
  const rollbackEndpoint = `/api/stores/${orgSlug}/${store.name}/rollback`;

  const { channel } = useChannel({
    token: socket_token as string | null,
    topic: `ui:store:${store.full_name}`,
  });

  // The explorer patches itself from this signal; the header stats and
  // op log still come through an Inertia partial reload.
  const [signal, setSignal] = React.useState<ChangeSignal | null>(null);
  const [clients, setClients] = React.useState<PresenceClient[]>([]);

  useChannelEvent<{ clients: PresenceClient[] }>(
    channel,
    "presence",
    (payload) => setClients(payload?.clients ?? []),
  );

  function handleRenamed(deviceId: string, name: string) {
    setClients((prev) =>
      prev.map((c) => (c.device_id === deviceId ? { ...c, name } : c)),
    );
  }

  useChannelEvent<ChangedPayload>(channel, "changed", (payload) => {
    router.reload({ only: ["store", "ops", "current_seq"] });
    setSignal({
      path: payload?.path ?? null,
      op: payload?.op ?? null,
      n: Date.now(),
    });
  });

  // Editor state — a single modal handles both create and edit. When
  // editingEntry is null we're in "create" mode; otherwise we're editing
  // the entry whose path matches.
  const [editorOpen, setEditorOpen] = React.useState(false);
  const [editingEntry, setEditingEntry] = React.useState<TreeEntry | null>(
    null,
  );

  function openCreate() {
    setEditingEntry(null);
    setEditorOpen(true);
  }

  function openEdit(entry: TreeEntry) {
    setEditingEntry(entry);
    setEditorOpen(true);
  }

  function refreshAfterWrite(path: string | null) {
    // The channel-driven `changed` event will also fire, but signalling
    // here closes the optimistic gap: the user sees their change land
    // immediately, not "soon after the WebSocket round-trips."
    router.reload({ only: ["store", "ops", "current_seq"] });
    setSignal({ path, op: null, n: Date.now() });
  }

  function handleDeleteStore() {
    const answer = window.prompt(
      `Deleting a store is permanent — its data, tokens, and webhooks all go with it.\n\nType "${store.name}" to confirm:`,
    );
    if (answer !== store.name) return;
    router.delete(`/${orgSlug}/stores/${store.name}`);
  }

  async function handleDelete(entry: TreeEntry) {
    if (!window.confirm(`Delete ${entry.path}?`)) return;

    try {
      const res = await fetch(entriesEndpoint, {
        method: "DELETE",
        credentials: "same-origin",
        headers: {
          "content-type": "application/json",
          accept: "application/json",
          ...(getCsrfHeader() || {}),
        },
        body: JSON.stringify({ path: entry.path }),
      });

      if (!res.ok) {
        const body = await res.json().catch(() => ({}));
        toast.error(body.error || body.detail || `Delete failed (HTTP ${res.status})`);
        return;
      }

      toast.success(`Deleted ${entry.path}`);
      refreshAfterWrite(entry.path);
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Network error — please retry");
    }
  }

  return (
    <>
      <Head title={store.full_name} />
      <div id="store-detail-page" className="space-y-6">
        {/* Header */}
        <div className="flex items-start gap-4">
          <Button variant="ghost" size="icon" asChild>
            <Link href={`/${orgSlug}/stores`}>
              <ArrowLeft className="w-4 h-4" />
            </Link>
          </Button>
          <div className="flex-1">
            <div className="flex items-center gap-3">
              <h1 className="text-2xl font-semibold tracking-tight text-foreground font-mono">
                {store.full_name}
              </h1>
              <Badge
                variant={store.status === "active" ? "default" : "secondary"}
              >
                {store.status}
              </Badge>
              {store.expires_at && (
                <Badge variant="outline">
                  Expires {new Date(store.expires_at).toLocaleString()}
                </Badge>
              )}
            </div>
            <p className="text-sm text-muted-foreground mt-1">
              Seq {current_seq} · {store.entry_count}{" "}
              {store.entry_count === 1 ? "entry" : "entries"}
            </p>
            <div className="mt-2">
              <PresenceStrip
                clients={clients}
                orgSlug={orgSlug}
                onRenamed={handleRenamed}
              />
            </div>
          </div>
          <div className="flex gap-2">
            <Button variant="outline" size="sm" asChild>
              <Link href={`/${orgSlug}/stores/${store.name}/webhooks`}>
                <Webhook className="w-4 h-4" />
                Webhooks
              </Link>
            </Button>
            <Button variant="outline" size="sm" asChild>
              <a
                href={`/api/stores/${orgSlug}/${store.name}/export`}
                target="_blank"
                rel="noopener noreferrer"
                title="Download a JSON export of this store"
              >
                <Download className="w-4 h-4" />
                Export
              </a>
            </Button>
            <Button
              id="delete-store"
              variant="outline"
              size="sm"
              className="text-destructive hover:text-destructive"
              onClick={handleDeleteStore}
            >
              <Trash2 className="w-4 h-4" />
              Delete
            </Button>
          </div>
        </div>

        {/* Tabs */}
        <Tabs defaultValue="data">
          <TabsList>
            <TabsTrigger value="data" className="gap-1.5">
              <FileText className="w-4 h-4" />
              Data
            </TabsTrigger>
            <TabsTrigger value="ops" className="gap-1.5">
              <ScrollText className="w-4 h-4" />
              Op Log
            </TabsTrigger>
            <TabsTrigger value="time" className="gap-1.5">
              <History className="w-4 h-4" />
              Time travel
            </TabsTrigger>
          </TabsList>

          <TabsContent value="data" className="space-y-3">
            <div className="flex justify-end">
              <Button size="sm" onClick={openCreate}>
                <Plus className="w-4 h-4" />
                New entry
              </Button>
            </div>

            {store.entry_count === 0 ? (
              <GettingStartedSnippets
                storeFullName={store.full_name}
                orgSlug={orgSlug}
              />
            ) : (
              <StoreExplorer
                entriesEndpoint={entriesEndpoint}
                logEndpoint={logEndpoint}
                signal={signal}
                onEdit={openEdit}
                onDelete={(entry) => void handleDelete(entry)}
              />
            )}
          </TabsContent>

          <TabsContent value="ops">
            {ops.length === 0 ? (
              <div className="flex flex-col items-center justify-center rounded-lg border border-dashed p-12 text-center">
                <ScrollText className="w-10 h-10 text-muted-foreground mb-4" />
                <h3 className="text-lg font-medium text-foreground">
                  No operations yet
                </h3>
                <p className="text-sm text-muted-foreground mt-1">
                  Operations will appear here as clients write data.
                </p>
              </div>
            ) : (
              <>
                <div className="rounded-lg border">
                  <Table>
                    <TableHeader>
                      <TableRow>
                        <TableHead className="text-right">Seq</TableHead>
                        <TableHead>Op</TableHead>
                        <TableHead>Path</TableHead>
                        <TableHead>Device</TableHead>
                        <TableHead>Time</TableHead>
                      </TableRow>
                    </TableHeader>
                    <TableBody>
                      {ops.map((op) => (
                        <TableRow key={op.store_seq}>
                          <TableCell className="text-right tabular-nums">
                            {op.store_seq}
                          </TableCell>
                          <TableCell>
                            <OpBadge op={op.op} />
                          </TableCell>
                          <TableCell className="font-mono text-sm">
                            {op.path}
                          </TableCell>
                          <TableCell className="font-mono text-xs text-muted-foreground">
                            {op.device_id
                              ? op.device_id.slice(0, 8) + "..."
                              : "--"}
                          </TableCell>
                          <TableCell className="text-muted-foreground">
                            {formatDateTime(op.inserted_at)}
                          </TableCell>
                        </TableRow>
                      ))}
                    </TableBody>
                  </Table>
                </div>
                <div className="mt-3">
                  <Button variant="outline" size="sm" asChild>
                    <Link href={`/${orgSlug}/stores/${store.name}/log`}>
                      View full audit log
                    </Link>
                  </Button>
                </div>
              </>
            )}
          </TabsContent>
          <TabsContent value="time">
            <TimeTravel
              diffEndpoint={diffEndpoint}
              rollbackEndpoint={rollbackEndpoint}
              currentSeq={current_seq}
              earliestSeq={earliest_seq}
              onRolledBack={() => refreshAfterWrite(null)}
            />
          </TabsContent>
        </Tabs>

        <EntryEditor
          mode={editingEntry ? "edit" : "create"}
          open={editorOpen}
          onOpenChange={setEditorOpen}
          endpoint={entriesEndpoint}
          path={editingEntry?.path}
          initialValue={editingEntry?.value}
          onSaved={(path) => refreshAfterWrite(path)}
        />
      </div>
    </>
  );
}

function getCsrfHeader(): Record<string, string> | null {
  if (typeof document === "undefined") return null;
  const meta = document.querySelector('meta[name="csrf-token"]');
  const token = meta?.getAttribute("content");
  return token ? { "x-csrf-token": token } : null;
}

function OpBadge({ op }: { op: string }) {
  const variant =
    op === "delete" ? "destructive" : op === "merge" ? "secondary" : "default";
  return <Badge variant={variant}>{op}</Badge>;
}

function formatDateTime(iso: string): string {
  return new Date(iso).toLocaleString("en-US", {
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  });
}
