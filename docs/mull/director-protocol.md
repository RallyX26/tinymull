# M1.5a — Core service protocol, version 1

Status: protocol and local socket merged; an opt-in fixed bridge write prototype is pending CI. No model integration enabled.

## Boundary and ownership

Core owns the authoritative world and all writes. Director and Control are separate clients. Neither runs model-generated softcode, logs in as a Wizard, receives an engine dbref capability, or accesses the SQLite database. An LLM produces proposals for Director; Director validates them and constructs requests using the typed protocol. Model, player and world text is never interpreted as a privileged command. The first vertical slice is restricted to geographic inspection and a single room membership operation.

The protocol implementation in `mux/include/mull_protocol.h` implements the request parser, role gate, typed backend interface and bounded response envelope. It deliberately has no transport, authentication, game database, or live engine adapter. The tests exercise the exact dispatcher using a deterministic **fake backend**, not yet a real-engine fake Director.

## Transport decision

M1.5b introduces the narrower [read-only socket prototype](read-socket.md): it accepts only the engine Unix UID and does not yet implement the separate-account role mapping described below. That broader policy remains planned.

### Target transport policy

Use a Core-owned Unix-domain stream socket for the first Linux implementation, disabled by default. No public TCP or HTTP administrative port. On Linux, authenticate the accepted connection from kernel-supplied peer credentials (`SO_PEERCRED`), map its UID to an administrator-configured server-side role, and use filesystem permissions on a protected socket directory as an additional barrier. Do not trust a claimed UID, role, dbref or principal in the request. Use separate dedicated service accounts for Core, Director, and Control; root and the operating-system owner of Core are trusted infrastructure. Refuse unsafe socket paths or ownership, unauthorized peers, and configurations that cannot enforce the credential policy. For containers, configure the mounted socket directory and UID mapping explicitly; a shared group or mounted volume alone is not authentication. Other OS transports require a separately reviewed equivalent.

Connections will be bounded, use LF-delimited frames, and have explicit read/write deadlines, connection and queue limits, and one in-flight request per connection. Reject oversized frames *before* buffering or parsing them. The adapter must schedule bounded typed work on the serialized engine thread; no blocking network read or inference on that thread. M1.5b implements socket I/O and peer-UID authentication for same-user reads. The optional fixed bridge write experiment is separately documented in [Director bridge](director-bridge.md); broad external writes remain disabled pending the remaining policy, replay and audit work.

## Request envelope

One UTF-8 JSON object per frame, maximum **1024 bytes excluding LF**. For v1 input only, use a restricted flat ASCII subset of JSON: ordinary quoted unescaped identifiers, nonnegative base-10 integers in the signed-int range, and JSON null. Space and tab between fields are accepted. Reject escapes, non-ASCII, CR, LF, controls, nested objects, arrays, booleans, fractions, exponents, duplicate keys, unknown fields, extra trailing bytes, and leading-zero numbers. This is an intentionally small transport contract for identity and scalar fields; future rich descriptions, manifests and structured content require a separately reviewed general-JSON codec and versioned limits rather than silently relaxing this parser.

Every request requires `v` (integer 1), `id` (canonical lowercase UUIDv4 for correlation), and `op` (exact name). Field order is immaterial. No client-supplied identity or authorization field. Request IDs are not object UUIDs, revision tokens, or durable idempotency keys.

| Operation | Additional fields | Minimum role |
| --- | --- | --- |
| `topology.page` | `cursor` nonnegative int, `limit` 1–8 scanned slots | Reader |
| `room.revision` | `room` canonical UUIDv4 | Reader |
| `room.region.check` | `room` UUID, `revision` opaque token, `region` UUID or actual JSON null to detach | RoomEditor |
| `room.region.set` | Same as check | RoomEditor |
| `prototype.bridge.create` | `first`, `second` canonical room UUIDs | RoomEditor, explicitly enabled development prototype |

A RoomEditor includes Reader permissions. None and unknown roles deny all operations before parsing; Reader cannot even preflight a mutation. The server must bind role to the connection; a backend is trusted in-process code, not caller-supplied. RoomEditor only means capability to submit the listed operation, not authority to bypass native checks or general Wizard access. Client UUIDs and tokens do not authorize anything.

Revision tokens are copied unchanged from the read result; v1 permits 1–131 ASCII letters, numbers, and `- / _ . ~`. Invalid room/region syntax is rejected by the envelope; live identity resolution, seal, native validation and freshness must still be checked by the real backend. A region of JSON null maps to native NOTHING (the diagnostic command's literal `none` is deliberately not part of the wire format).

Example requests (identifiers illustrative):

```json
{"v":1,"id":"10000000-0000-4000-8000-000000000001","op":"topology.page","cursor":0,"limit":8}
{"v":1,"id":"10000000-0000-4000-8000-000000000002","op":"room.revision","room":"20000000-0000-4000-8000-000000000002"}
{"v":1,"id":"10000000-0000-4000-8000-000000000003","op":"room.region.check","room":"20000000-0000-4000-8000-000000000002","revision":"opaque-token-from-read","region":null}
```

## Response envelope

Maximum **32768 bytes excluding LF**. Every response is a JSON object with integer `v:1`, request UUID `id` (null when the full request was not valid or the caller was not authenticated), string `status`, and `data`. Unsupported version may echo a validated ID. Unknown/unauthenticated principals get `forbidden` without revealing parse or backend state. A syntactically valid but capability-denied request echoes its validated request ID. Error data is always null. Never reflect raw untrusted strings, secrets, internal SQL errors, or commands.

| Operation | Successful data |
| --- | --- |
| topology.page | Native [schema 2 topology page](topology-identity.md) as a JSON object, not a JSON-encoded string |
| room.revision | Opaque revision token string |
| room.region.check | `{"eligible":true}` (not a reservation or grant) |
| room.region.set | `{"committed":true}` only after native commit or verified no-op |

Stable status codes: `ok`, `invalid_request`, `unsupported_version`, `forbidden`, `identity_unsealed`, `invalid_page`, `invalid_room`, `invalid_region`, `stale_revision`, `unsafe_room`, `assignment_forbidden`, `storage_conflict`, `storage_error`, `response_limit`, `internal_error`, `not_implemented`.

```json
{"v":1,"id":"10000000-0000-4000-8000-000000000003","status":"stale_revision","data":null}
```

The dispatcher calls at most one appropriate backend method for a request. The trusted topology backend must supply a complete native JSON object; it must not pass through model text. Token and response length/framing are checked. Mutation success data is fixed-size, so a large payload cannot replace a success reply after commit. A topology response is a bounded observed page, not a frozen world snapshot.

## Failure and replay semantics

A successful preflight is advisory; commit rechecks current native state and the revision in the serialized engine thread. Ordinary engine persistence and revision guarantees are those of [M1.4b](room-mutation.md). On stale revision, re-read and replan; on storage conflict or storage error, stop and reconcile instead of blindly retrying. A socket timeout/disconnect does not imply a mutation failed. Until a durable principal/request-id/fingerprint/result ledger exists, the request ID is **correlation only**, not an exactly-once or replay protection guarantee. Session-scoped revision tokens alone do not give durable replay attribution. A future general-purpose write adapter must bind durable request identity and audit record to the mutation, define same-ID/different-body rejection, and provide reconciliation of uncertain results before broader use. The opt-in fixed diagnostic is a disposable-world experiment with no such guarantee. Do not use production HDM worlds for draft transport tests.

## Verification

`bash tools/mull/verify-protocol.sh` compiles the actual C++17 header using strict warnings and tests exact envelope parsing, unknown/duplicate fields, type/range/size rejection, invalid UUID/token encoding, unauthenticated and read-only denial without backend calls, capability-allowed dispatch, stale and storage result handling, fixed successful mutation results, and output bounds. Both CI lanes run the standalone gate in addition to existing native persistence and smoke tests. A same-UID authenticated socket and read-only scout now exist. The opt-in fixed bridge client is covered by an additional real-engine test; full manifest materialization remains future work.
