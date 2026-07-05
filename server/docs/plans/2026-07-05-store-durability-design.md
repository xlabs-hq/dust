# Store data durability: seq-regression guard + snapshot backups

*2026-07-05 — prompted by real drift found in dev: `dev/blog` had
`entry_count: 7` in Postgres while its SQLite file was gone (`priv/stores/`
is gitignored; a repo clean deleted it). In prod the same failure mode —
losing the `STORE_DATA_DIR` volume while Postgres survives — would lose
customer store contents while orgs/tokens/billing live on.*

## Invariant that makes detection sound

Every write commits to SQLite first, then mirrors `current_seq` to
Postgres (`Writer.update_store_metadata`). So in healthy operation
Postgres ≤ SQLite, always. **SQLite seq < Postgres seq therefore has
exactly one meaning: the data file was lost, truncated, or replaced.**
No false positives; a crash between the two writes leaves Postgres
behind, which is fine and silent.

## Part 1 — seq-regression guard (detect + contain)

The hazard beyond data loss itself: a recreated file restarts seq at 0.
Consumers (SDK caches, webhooks with `last_delivered_seq`, catch-up)
remember the old high-water mark and silently ignore everything until
seq passes it again.

On `Writer.init` (the single write choke point):

1. Compare SQLite seq (`max(store_ops, store_snapshots, seq_floor)`)
   against Postgres `store.current_seq`.
2. On regression: log an error, stamp `integrity_alert_at` +
   `integrity_note` on the store row, and write `seq_floor =
   postgres_seq` into a new `store_meta` key/value table in the SQLite
   file. All future `next_seq` computations take `max(ops, snapshots,
   seq_floor) + 1`, so writes resume **above** the old high-water mark
   and consumers recover naturally.
3. Restores get the same treatment for free: restoring yesterday's
   backup rewinds SQLite, the guard fires, seq fast-forwards, nothing
   downstream breaks; the alert tells the operator data may be missing.

Admin: overview gains an integrity-alerts count (red when nonzero);
store detail shows the alert banner with the note and an Acknowledge
action that clears the flag (the seq floor stays).

## Part 2 — snapshot backups to object storage

**Why not Litestream:** it wants a static list of database files;
Dust creates one SQLite file per store at runtime. An app-level worker
enumerates stores from Postgres, so new stores are covered on the next
run with zero config. (Litestream remains a fine belt-and-braces add-on
later for point-in-time recovery on a known-busy store.)

`Dust.Workers.StoreBackup` (Oban cron, hourly, queue `:default`):

- For each active store with a data file: `VACUUM INTO` a temp file
  (online-safe consistent snapshot under WAL), gzip, upload to
  S3-compatible storage via Req's built-in `aws_sigv4` signing —
  no new dependencies.
- Object key: `stores/<org-slug>/<store-name>/<utc-iso>.db.gz`.
- Skip unchanged stores: remember `current_seq` at last backup in
  `store_meta` (`backup_seq`); back up only when seq advanced.
- Retention: keep the newest N per store (default 48), delete the rest;
  bucket lifecycle rules can add long-term tiers independently.

Config (all optional; worker no-ops when unset, like Stripe). Prod runs
on Hetzner, so the target is Hetzner Object Storage — S3-compatible, and
in the same network neighbourhood as the node:

```
BACKUP_S3_ENDPOINT   # bucket URL, e.g. https://<bucket>.fsn1.your-objectstorage.com
BACKUP_S3_REGION     # Hetzner uses the location, e.g. fsn1
BACKUP_S3_ACCESS_KEY_ID  BACKUP_S3_SECRET_ACCESS_KEY
```

Restore path (runbook, not code, v1): download the newest object, gunzip
into `STORE_DATA_DIR/<org>/<store>.db`, start writing — the seq guard
fast-forwards and flags the store automatically.

Out of scope: Postgres backups (host-level concern — confirm the
provider snapshots it), file blobs under `Dust.Files` (same worker
pattern can extend to them next).

## Testing

- Guard: write ops → `StoreDB.delete` the file → write again → new op's
  seq continues above the Postgres mark; alert stamped; acknowledge
  clears. Restore-shaped test: replace file with an older copy.
- Backup: Bypass as the S3 endpoint; assert PUT with signed headers,
  gzip round-trip, skip-when-unchanged, retention pruning DELETEs.
