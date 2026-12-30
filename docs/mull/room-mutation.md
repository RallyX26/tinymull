# M1.4b — native room membership commit

Status: merged in PR #16 after CI run #24 passed both engine lanes. The first typed operation is intentionally limited to one room's direct REGION field.

## Native contract

- `@mullroomzone <room-uuid>=<revision>,<region-uuid|none>` is a #1-only administrative diagnostic, not a Director transport. It accepts the opaque token issued by `mullroomrevision` and a canonical destination UUID or exact `none`. There is no mutating expression function.
- The engine re-resolves UUIDs and revalidates the preflight at commit time in its serialized engine thread. Invalid identity coverage, stale tokens, root/legacy/invalid rooms, invalid destination, native region rules, and flags/powers that would be stripped by @chzone all prevent mutation.
- The SQLite storage operation owns a new transaction, refuses preexisting transactions or active statements, takes a writer reservation, and executes a parameterized conditional UPDATE comparing persisted zone, flags and powers. Exactly one matched row is required; zero rows is a storage conflict. A statement or commit failure rolls back the owned transaction; an unrecoverable rollback failure stops the process rather than leaving an active transaction for unrelated writes to commit.
- Only after COMMIT succeeds does the engine publish the new in-memory zone, advance the room revision and invalidate the old/new zone and inter-zone route caches for navigable rooms. A successful no-op verifies the stored row but does not advance the token or invalidate routes.
- Success: `MULL room membership committed.` Rejections use the preflight error vocabulary plus `#-1 MULL STORAGE CONFLICT` or `#-1 MULL STORAGE ERROR`. The engine logs storage rejection. No in-memory room, revision or routing changes are published on rejection.

## Scope and durability

The engine owns its SQLite database exclusively; arbitrary online DB manipulation, customized triggers and direct Director writes are unsupported. The integration fixture installs temporary fault triggers only in a disposable test database. The transaction is SQLite-committed and survives process restart. This slice retains upstream WAL/synchronous=NORMAL settings, so it does not promise survival of sudden power loss before synchronization. It does not implement multi-object atomic transactions, world-wide revisions, an audit journal, authenticated network transport, or model integration. The command is an engineering test seam, not an ordinary-client protocol.

## Acceptance

Storage tests must demonstrate successful compare-and-set, stale/missing rows, mismatched persisted security fields, no-op, nested transaction refusal, rollback after an update failure, zero-row conflict, recovery and reopening. Real-engine tests must demonstrate valid change, stale/invalid/unsafe/mortal rejection, route query after a cross-region move, a persisted result after warm restart, storage failure rollback (including AFTER UPDATE RAISE(FAIL)), zero-row rejection, unchanged revision and route on failure, recovery and persisted detach, and unsealed refusal. Both JIT and interpreter CI lanes must pass.

## Next gate

Define authenticated typed request/response envelopes, replay/retry and event/audit semantics, and run a deterministic fake Director through the real engine-side boundary. Expand to multi-object transactions and Genesis only after the boundary is proven.
