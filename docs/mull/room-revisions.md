# M1.4a — room membership revisions and typed preflight

Status: merged in PR #15 after run #22 passed both engine CI lanes. This is a diagnostic predecessor to a durable native mutation, not a write API.

## Scope and contract

- `mullroomrevision(room_uuid)` (Wizard only) requires sealed identity coverage and a verified live room, excluding #0 and rooms with legacy or invalid zone ancestry. It returns an opaque token bound to the runtime epoch, room UUID, direct REGION UUID (or none) and a monotonic change sequence. Store the entire token unchanged; its representation is not a versioned external wire format.
- `mullroomzonecheck(room_uuid,expected_token,destination)` (#1 only) checks one typed proposal: set the direct REGION membership to the given canonical region UUID or the exact literal `none`. It returns `1` if eligible in current memory, not an authorization grant or commitment. No object, attribute, flag, power, lock, topology or route change is performed.
- A stale or foreign token returns `#-1 STALE MULL REVISION`. Wrong room type, retired UUID, legacy ancestry and #0 are rejected. Unknown, non-REGION or invalid destination is rejected, as are invalid REGION assignments and disabled zones. Ordinary rooms whose flags or powers would be stripped by native @chzone are excluded from this first typed operation to avoid bypassing that security policy.
- Real changes through native `s_Zone` advance the affected room's sequence; repeat assignment of the same zone and changes to other rooms do not. A move away and back (ABA) is still stale. The epoch is random and resets at database teardown, restart or sequence exhaustion; no token is usable across these boundaries. UUIDs prevent reuse of a retired room's dbref.

The token is specific to direct room membership. It does not assert consistency of a multi-page topology view, destination ancestry across requests, room descriptions, permissions, other properties, or revision history across restarts. The preflight recomputes current hierarchy and native assignment rules; a future commit must do the same immediately before writing. Startup-only raw zone reference repair/load occurs under a new runtime epoch; out-of-band database editing while the engine is running is unsupported. The native legacy-zone-member check can scan the database; this is an administrative diagnostic, not a player hot-path operation.

## Acceptance

Real-engine integration must prove token issuance, unchanged membership after preflight, valid none and REGION destinations, invalid UUID/type/legacy cases, root exclusion, no-op/unrelated edit stability, stale move and ABA, restart invalidation and unsealed denial. Mortal smoke test must deny both functions. Both JIT and interpreter lanes must pass.

## Next gate

Implement the typed commit only after SQLite can verify and atomically persist the expected zone transition, detect a missing row or failure without changing in-memory state, update the revision after success, invalidate route caches, and revalidate all authority and hierarchy constraints. Test rejection and restart durability with a deterministic fake Director before exposing a network mutation API. No arbitrary model-generated softcode.
