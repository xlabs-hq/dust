import React from "react";
import { Head, Link, router, usePage } from "@inertiajs/react";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/Card";
import { Badge } from "@/components/ui/Badge";
import { Button } from "@/components/ui/Button";
import { useChannel, useChannelEvent } from "@/lib/use-channel";
import type { SharedProps } from "@/types";
import { Activity, Database, FileText, Key, Plus, Webhook } from "lucide-react";

interface UsageDimension {
  used: number;
  limit: number | null;
}

interface DashboardProps extends SharedProps {
  stats: {
    stores: number;
    tokens: number;
    entries: number;
  };
  usage: {
    plan: string;
    retention_days: number;
    stores: UsageDimension;
    keys: { store: string | null; used: number; limit: number };
    storage: UsageDimension;
  };
  activity: Array<{
    store: string;
    seq: number;
    op: string;
    path: string;
    at: string;
  }>;
  webhooks: { total: number; failing: number };
}

export default function DashboardIndex() {
  const {
    current_user,
    current_organization,
    socket_token,
    stats,
    usage,
    activity,
    webhooks,
  } = usePage<DashboardProps>().props;

  const orgSlug = current_organization?.slug || "";
  const displayName = current_user?.name || current_user?.email || "there";
  const isEmpty = stats.stores === 0;

  const { channel } = useChannel({
    token: socket_token as string | null,
    topic: `ui:org:${orgSlug}`,
  });

  useChannelEvent(channel, "changed", () => {
    router.reload({ only: ["stats", "usage", "activity", "webhooks"] });
  });

  return (
    <>
      <Head title="Dashboard" />
      <div id="dashboard-page" className="space-y-6">
        <div>
          <h1 className="text-2xl font-semibold tracking-tight text-foreground">
            Dashboard
          </h1>
          <p className="text-sm text-muted-foreground mt-1">
            Welcome back, {displayName}
          </p>
        </div>

        {isEmpty && (
          <Card className="border-dashed">
            <CardHeader>
              <CardTitle className="text-xl">
                Create your first store
              </CardTitle>
              <CardDescription>
                A store is a named, reactive map of keys and values. Every
                connected client subscribes to it and reacts to changes in
                real time.
              </CardDescription>
            </CardHeader>
            <CardContent>
              <Link href={`/${orgSlug}/stores/new`}>
                <Button size="lg" className="gap-2">
                  <Plus className="w-4 h-4" />
                  New store
                </Button>
              </Link>
            </CardContent>
          </Card>
        )}

        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          <StatCard
            href={`/${orgSlug}/stores`}
            icon={<Database className="w-4 h-4" />}
            label="Stores"
            value={stats.stores}
            hint="Total data stores in this organization"
          />
          <StatCard
            href={`/${orgSlug}/tokens`}
            icon={<Key className="w-4 h-4" />}
            label="Tokens"
            value={stats.tokens}
            hint="Active API tokens"
          />
          <StatCard
            icon={<FileText className="w-4 h-4" />}
            label="Entries"
            value={stats.entries}
            hint="Total entries across all stores"
          />
        </div>

        <Card id="usage-card">
          <CardHeader className="flex flex-row items-start justify-between space-y-0">
            <div>
              <CardTitle>Usage</CardTitle>
              <CardDescription>
                Against your plan&rsquo;s limits · ops retained{" "}
                {usage.retention_days} days
              </CardDescription>
            </div>
            <div className="flex items-center gap-3">
              <Badge className="capitalize">{usage.plan}</Badge>
              {usage.plan === "free" && (
                <Link
                  href={`/${orgSlug}/settings#billing`}
                  className="text-sm text-primary hover:underline"
                >
                  Upgrade
                </Link>
              )}
            </div>
          </CardHeader>
          <CardContent>
            <div className="grid gap-6 sm:grid-cols-3">
              <UsageBar
                label="Stores"
                used={usage.stores.used}
                limit={usage.stores.limit}
                format={(n) => String(n)}
              />
              <UsageBar
                label={
                  usage.keys.store
                    ? `Keys — largest store (${usage.keys.store})`
                    : "Keys per store"
                }
                used={usage.keys.used}
                limit={usage.keys.limit}
                format={formatCount}
              />
              <UsageBar
                label="File storage"
                used={usage.storage.used}
                limit={usage.storage.limit}
                format={formatBytes}
              />
            </div>
          </CardContent>
        </Card>

        <div className="grid gap-4 lg:grid-cols-3">
          <Card className="lg:col-span-2" id="activity-card">
            <CardHeader>
              <CardTitle className="flex items-center gap-2">
                <Activity className="w-4 h-4" />
                Recent activity
              </CardTitle>
              <CardDescription>
                Latest writes across your stores — updates live
              </CardDescription>
            </CardHeader>
            <CardContent>
              {activity.length === 0 ? (
                <p className="text-sm text-muted-foreground">
                  Writes will appear here as they happen.
                </p>
              ) : (
                <ul className="space-y-2">
                  {activity.map((item) => (
                    <li
                      key={`${item.store}-${item.seq}`}
                      className="flex items-center gap-2 text-xs font-mono"
                    >
                      <OpBadge op={item.op} />
                      <Link
                        href={`/${orgSlug}/stores/${item.store}`}
                        className="text-muted-foreground hover:text-foreground shrink-0"
                      >
                        {item.store}
                      </Link>
                      <span className="truncate">{item.path}</span>
                      <span className="ml-auto text-muted-foreground whitespace-nowrap">
                        {formatDateTime(item.at)}
                      </span>
                    </li>
                  ))}
                </ul>
              )}
            </CardContent>
          </Card>

          <Card id="webhook-health-card">
            <CardHeader>
              <CardTitle className="flex items-center gap-2">
                <Webhook className="w-4 h-4" />
                Webhooks
              </CardTitle>
              <CardDescription>Delivery health</CardDescription>
            </CardHeader>
            <CardContent className="space-y-3 text-sm">
              <div className="flex items-center justify-between">
                <span className="text-muted-foreground">Endpoints</span>
                <span className="font-medium tabular-nums">
                  {webhooks.total}
                </span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-muted-foreground">
                  Failing or disabled
                </span>
                <span
                  className={[
                    "font-medium tabular-nums",
                    webhooks.failing > 0 ? "text-destructive" : "",
                  ].join(" ")}
                >
                  {webhooks.failing}
                </span>
              </div>
              {webhooks.failing > 0 && (
                <p className="text-xs text-muted-foreground">
                  Check the webhooks page of the affected store to ping or
                  re-enable the endpoint.
                </p>
              )}
            </CardContent>
          </Card>
        </div>
      </div>
    </>
  );
}

function StatCard({
  href,
  icon,
  label,
  value,
  hint,
}: {
  href?: string;
  icon: React.ReactNode;
  label: string;
  value: number;
  hint: string;
}) {
  const card = (
    <Card className={href ? "transition-colors hover:border-foreground/20" : ""}>
      <CardHeader>
        <CardDescription className="flex items-center gap-2">
          {icon}
          {label}
        </CardDescription>
        <CardTitle className="text-3xl tabular-nums">{value}</CardTitle>
      </CardHeader>
      <CardContent>
        <p className="text-xs text-muted-foreground">{hint}</p>
      </CardContent>
    </Card>
  );

  return href ? (
    <Link href={href} className="block">
      {card}
    </Link>
  ) : (
    card
  );
}

function UsageBar({
  label,
  used,
  limit,
  format,
}: {
  label: string;
  used: number;
  limit: number | null;
  format: (n: number) => string;
}) {
  const pct = limit === null ? 0 : Math.min(100, (used / limit) * 100);
  const tone =
    limit !== null && pct >= 90
      ? "bg-destructive"
      : limit !== null && pct >= 70
        ? "bg-amber-500"
        : "bg-primary";

  return (
    <div>
      <div className="flex items-baseline justify-between gap-2 mb-1.5">
        <span className="text-xs text-muted-foreground truncate">{label}</span>
        <span className="text-xs font-medium tabular-nums whitespace-nowrap">
          {format(used)}
          <span className="text-muted-foreground font-normal">
            {" "}
            / {limit === null ? "unlimited" : format(limit)}
          </span>
        </span>
      </div>
      <div className="h-1.5 rounded-full bg-muted overflow-hidden">
        <div
          className={`h-full rounded-full ${limit === null ? "bg-muted-foreground/30" : tone}`}
          style={{ width: limit === null ? "100%" : `${pct}%` }}
        />
      </div>
    </div>
  );
}

function OpBadge({ op }: { op: string }) {
  const variant =
    op === "delete" ? "destructive" : op === "merge" ? "secondary" : "outline";
  return (
    <Badge variant={variant} className="text-[10px] px-1.5 py-0 shrink-0">
      {op}
    </Badge>
  );
}

function formatCount(n: number): string {
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`;
  if (n >= 1_000) return `${(n / 1_000).toFixed(1)}k`;
  return String(n);
}

function formatBytes(n: number): string {
  if (n >= 1_000_000_000) return `${(n / 1_000_000_000).toFixed(1)} GB`;
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)} MB`;
  if (n >= 1_000) return `${(n / 1_000).toFixed(1)} kB`;
  return `${n} B`;
}

function formatDateTime(iso: string): string {
  return new Date(iso).toLocaleString("en-US", {
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  });
}
