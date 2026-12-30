# M1.3b1 — migration and coverage seal

Status: verified and merged in PR #13. Run #18: JIT 31/37 and interpreter 30/37, zero failures; all nine native identity and migration gates passed in both lanes. M1.3a merged in PR #12.

## Operator contract

IDs must never be regenerated just because a read or restart encounters missing metadata. A new minimal TinyMULL world is automatically sealed after native bootstrap verifies full UUID coverage. An existing database without a coverage marker remains unsealed and legacy objects can remain unassigned. No model, ordinary Wizard, or player can initiate migration: perform this one-time maintenance as God (#1), preferably against a backed-up world with gameplay paused.

- `@mullidentity status` reports sealed/unsealed/invalid.
- `@mullidentity migrate=0` scans at most 32 dbref slots, allocating IDs only for existing objects that do not have them (including pending-destruction live objects). Repeat the returned next cursor until the end. Empty pages are possible. A retry retains IDs already assigned. Explicit page allocation is incremental, not an atomic transaction.
- `@mullidentity seal` performs a deliberate full-world audit of all live objects, rejects missing/malformed/duplicate UUIDs, flushes pending attribute writes, and persists the coverage marker only after the audit. It can be retried safely. It is a maintenance operation, potentially expensive for a large world.
- A sealed world refuses the migration command, and a missing or malformed identity causes boot to fail closed. Restore a valid backup rather than invent an ID. Duplicate IDs also fail on an unsealed world. Ordinary new object allocation remains active whether sealed or unsealed.

The marker is built-in native-only attribute 236 (`*MULLIDENTITYCOVERAGE`) on #0, with bare value `1`. It is protected from normal and raw attribute writes, clone, decompile and ownership transfer. It is exported/imported through the native flatfile path alongside UUIDs. A malformed marker or one located on a different live object is invalid. The marker and all assigned UUIDs are preserved by native backup and restore; deliberate offline deletion of the marker itself can make a sealed copy look unsealed (offline storage is trusted). There is no automatic unseal or repair command.

The engine still has no external mutation API or identity-based topology schema. The latter is the next slice (M1.3b2); a separate world-instance/epoch ID and revision system are needed before Director writes. UUID coverage is not authorization.

## CI acceptance

- Fresh bootstrap auto-seals, native flatfile transport retains marker and UUIDs, sealed missing identity fails boot without replacement.
- Simulated pre-coverage world stays unassigned until explicit migration.
- Bounded sparse pages, exact next cursor, premature seal refusal, restart/resume with idempotent first page, existing ID stability, final seal and refusal to migrate sealed world, warm restart.
- Invalid marker format must prevent boot even if UUID corruption also exists. Existing duplicate-identity and REGION regression gates must remain green.
- Both interpreter and JIT integration jobs must pass; local coverage primitive checks cannot substitute for engine evidence.
