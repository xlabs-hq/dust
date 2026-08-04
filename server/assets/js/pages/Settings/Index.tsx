import React, { useState } from "react";
import { Head, router, usePage } from "@inertiajs/react";
import { Badge } from "@/components/ui/Badge";
import { Button } from "@/components/ui/Button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/Card";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/Table";
import { api } from "@/lib/api";
import type { SharedProps } from "@/types";

interface Member {
  id: string;
  email: string;
  name: string | null;
  role: string;
  is_you: boolean;
  inserted_at: string;
}

interface McpSession {
  id: string;
  client_name: string | null;
  client_version: string | null;
  last_activity_at: string;
  expires_at: string;
}

interface BillingInfo {
  plan: string;
  configured: boolean;
  subscription: {
    status: string;
    plan: string | null;
    interval: string | null;
    current_period_end: string | null;
    cancel_at_period_end: boolean;
  } | null;
}

interface SettingsProps extends SharedProps {
  organization: {
    id: string;
    name: string;
    slug: string;
    inserted_at: string;
  };
  members: Member[];
  can_manage_members: boolean;
  mcp_sessions: McpSession[];
  billing: BillingInfo;
}

export default function SettingsIndex() {
  const { organization, members, can_manage_members, mcp_sessions, billing } =
    usePage<SettingsProps>().props;

  return (
    <>
      <Head title="Settings" />
      <div id="settings-page" className="space-y-6">
        <div>
          <h1 className="text-2xl font-semibold tracking-tight text-foreground">
            Settings
          </h1>
          <p className="text-sm text-muted-foreground mt-1">
            Organization settings and membership
          </p>
        </div>

        <Card>
          <CardHeader>
            <CardTitle>Organization</CardTitle>
            <CardDescription>
              Basic information about your organization
            </CardDescription>
          </CardHeader>
          <CardContent>
            <dl className="grid grid-cols-[auto_1fr] gap-x-8 gap-y-3 text-sm">
              <dt className="text-muted-foreground">Name</dt>
              <dd className="font-medium">{organization.name}</dd>
              <dt className="text-muted-foreground">Slug</dt>
              <dd className="font-mono">{organization.slug}</dd>
              <dt className="text-muted-foreground">Created</dt>
              <dd>{formatDate(organization.inserted_at)}</dd>
            </dl>
          </CardContent>
        </Card>

        <BillingCard slug={organization.slug} billing={billing} />

        <Card>
          <CardHeader>
            <CardTitle>Members</CardTitle>
            <CardDescription>
              People with access to this organization
            </CardDescription>
          </CardHeader>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Email</TableHead>
                  <TableHead>Name</TableHead>
                  <TableHead>Role</TableHead>
                  <TableHead>Joined</TableHead>
                  <TableHead />
                </TableRow>
              </TableHeader>
              <TableBody>
                {members.map((member) => (
                  <MemberRow
                    key={member.id}
                    member={member}
                    slug={organization.slug}
                    canManage={can_manage_members}
                  />
                ))}
              </TableBody>
            </Table>
          </CardContent>
        </Card>

        <Card id="mcp-clients">
          <CardHeader>
            <CardTitle>Connected AI clients</CardTitle>
            <CardDescription>
              MCP clients (Claude, Cursor, ChatGPT…) authorized to act as you
            </CardDescription>
          </CardHeader>
          <CardContent>
            {mcp_sessions.length === 0 ? (
              <p className="text-sm text-muted-foreground">
                No MCP clients connected. Point one at{" "}
                <code className="font-mono text-xs">
                  {typeof window !== "undefined"
                    ? `${window.location.origin}/mcp`
                    : "/mcp"}
                </code>{" "}
                to get started.
              </p>
            ) : (
              <ul className="divide-y">
                {mcp_sessions.map((session) => (
                  <li
                    key={session.id}
                    className="flex items-center gap-3 py-2.5 text-sm"
                  >
                    <div className="min-w-0 flex-1">
                      <span className="font-medium">
                        {session.client_name || "Unknown client"}
                      </span>
                      {session.client_version && (
                        <span className="ml-1.5 text-xs text-muted-foreground">
                          v{session.client_version}
                        </span>
                      )}
                      <p className="text-xs text-muted-foreground">
                        Last active {formatDate(session.last_activity_at)} ·
                        expires {formatDate(session.expires_at)}
                      </p>
                    </div>
                    <Button
                      variant="outline"
                      size="sm"
                      onClick={() => {
                        if (
                          window.confirm(
                            "Disconnect this client? It will need to re-authorize.",
                          )
                        ) {
                          router.delete(
                            `/${organization.slug}/settings/mcp-sessions/${session.id}`,
                          );
                        }
                      }}
                    >
                      Disconnect
                    </Button>
                  </li>
                ))}
              </ul>
            )}
          </CardContent>
        </Card>
      </div>
    </>
  );
}

const ROLES = ["owner", "admin", "member", "guest"];

function MemberRow({
  member,
  slug,
  canManage,
}: {
  member: Member;
  slug: string;
  canManage: boolean;
}) {
  return (
    <TableRow>
      <TableCell className="font-medium">
        {member.email}
        {member.is_you && (
          <span className="ml-1.5 text-xs text-muted-foreground">(you)</span>
        )}
      </TableCell>
      <TableCell className="text-muted-foreground">
        {member.name || "--"}
      </TableCell>
      <TableCell>
        {canManage ? (
          <select
            id={`member-role-${member.id}`}
            value={member.role}
            onChange={(e) =>
              router.patch(`/${slug}/settings/members/${member.id}`, {
                role: e.target.value,
              })
            }
            className="rounded-md border bg-background px-2 py-1 text-sm capitalize"
          >
            {ROLES.map((role) => (
              <option key={role} value={role}>
                {role}
              </option>
            ))}
          </select>
        ) : (
          <RoleBadge role={member.role} />
        )}
      </TableCell>
      <TableCell className="text-muted-foreground">
        {formatDate(member.inserted_at)}
      </TableCell>
      <TableCell className="text-right">
        {canManage && !member.is_you && (
          <Button
            variant="ghost"
            size="sm"
            className="text-muted-foreground hover:text-destructive"
            onClick={() => {
              if (window.confirm(`Remove ${member.email} from the organization?`)) {
                router.delete(`/${slug}/settings/members/${member.id}`);
              }
            }}
          >
            Remove
          </Button>
        )}
      </TableCell>
    </TableRow>
  );
}

function BillingCard({
  slug,
  billing,
}: {
  slug: string;
  billing: BillingInfo;
}) {
  const [pending, setPending] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [interval, setInterval] = useState<"month" | "year">("month");
  const sub = billing.subscription;
  const paid = billing.plan !== "free";
  const price = (monthly: number) =>
    interval === "month" ? `$${monthly}/mo` : `$${monthly * 10}/yr`;

  const redirect = async (action: string, body?: Record<string, unknown>) => {
    setPending(action);
    setError(null);
    const response = await api.post<{ url?: string; error?: string }>(
      `/${slug}/billing/${action === "portal" ? "portal" : "checkout"}`,
      body,
    );
    if (response.ok && response.data.url) {
      window.location.assign(response.data.url);
    } else {
      setPending(null);
      setError(response.data.error ?? "Something went wrong. Please try again.");
    }
  };

  return (
    <Card id="billing">
      <CardHeader>
        <CardTitle>Billing</CardTitle>
        <CardDescription>Your plan and payment settings</CardDescription>
      </CardHeader>
      <CardContent className="space-y-4">
        <dl className="grid grid-cols-[auto_1fr] gap-x-8 gap-y-3 text-sm">
          <dt className="text-muted-foreground">Plan</dt>
          <dd>
            <Badge variant={paid ? "default" : "outline"} className="capitalize">
              {billing.plan}
            </Badge>
            {sub?.status === "past_due" && (
              <span className="ml-2 text-destructive">
                Payment past due — update your card in the billing portal.
              </span>
            )}
          </dd>
          {sub?.current_period_end && (
            <>
              <dt className="text-muted-foreground">
                {sub.cancel_at_period_end ? "Ends" : "Renews"}
              </dt>
              <dd>{formatDate(sub.current_period_end)}</dd>
            </>
          )}
        </dl>

        {!billing.configured && (
          <p className="text-sm text-muted-foreground">
            Billing isn&rsquo;t configured on this server.
          </p>
        )}

        {billing.configured && (
          <div className="space-y-3">
            {billing.plan !== "team" && (
              <label className="flex w-fit cursor-pointer items-center gap-2 text-sm text-muted-foreground">
                <input
                  id="billing-yearly"
                  type="checkbox"
                  checked={interval === "year"}
                  onChange={(e) => setInterval(e.target.checked ? "year" : "month")}
                  className="accent-foreground"
                />
                Pay yearly — two months free
              </label>
            )}
            <div className="flex flex-wrap items-center gap-2">
              {billing.plan !== "pro" && billing.plan !== "team" && (
                <Button
                  id="upgrade-pro"
                  disabled={pending !== null}
                  onClick={() => redirect("pro", { plan: "pro", interval })}
                >
                  Upgrade to Pro — {price(12)}
                </Button>
              )}
              {billing.plan !== "team" && (
                <Button
                  id="upgrade-team"
                  variant={billing.plan === "pro" ? "default" : "secondary"}
                  disabled={pending !== null}
                  onClick={() => redirect("team", { plan: "team", interval })}
                >
                  Upgrade to Team — {price(49)}
                </Button>
              )}
              {paid && (
                <Button
                  id="manage-billing"
                  variant="outline"
                  disabled={pending !== null}
                  onClick={() => redirect("portal")}
                >
                  Manage billing
                </Button>
              )}
            </div>
          </div>
        )}

        {error && <p className="text-sm text-destructive">{error}</p>}
      </CardContent>
    </Card>
  );
}

function RoleBadge({ role }: { role: string }) {
  const variant = role === "owner" ? "default" : role === "admin" ? "secondary" : "outline";
  return <Badge variant={variant}>{role}</Badge>;
}

function formatDate(iso: string): string {
  return new Date(iso).toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
  });
}
