# TinyMULL M1.2a: Native zone ancestry preflight

Status: merged read-only precursor to REGION (PR #9, issue #3). Both JIT and interpreter CI passed: 61 test targets passed, 13 configuration-dependent skips, all five ancestry assertions passed in both configurations. M1.2b adds [strict spatial REGIONs](regions.md).

## Why preflight first?

TinyMUX's native Zone relation already provides the physical *metadata* grouping we need, independent of object Location and softcode Parent. But native zones can also grant control through Enter locks and supply ambient commands or exits. Introducing a settable REGION flag before its assignment, permission and movement rules are implemented could accidentally grant privileges or allow invalid hierarchies.

This slice adds a shared native validator and privileged diagnostic. It does not change any existing zone's permissions or mutation behavior. A legacy native zone may be cyclic or over-depth; MULL detects and reports that without silently fixing the database. REGION conversion and write-side rejection will be separate.

## Native contract

`MullZonePath mull_zone_ancestry(dbref subject, bool (*accept_zone)(dbref) = nullptr)`:

- Read the existing Zone chain directly, from direct zone toward the root. The subject is excluded from the ancestor array. A root has no ancestors.
- Require a live subject and live ROOM or THING ancestors; an optional callable imposes additional eligibility for a future strict REGION-only ancestry policy.
- Stop at NOTHING, invalid or GOING object, invalid type/predicate, repeated dbref (including a return to the subject), or the hard cap of 32 ancestors.
- Return a status, a bounded prefix, and the first terminal/offending reference. The caller **must require Ok** before treating the prefix as a valid complete hierarchy. At exactly 32 ancestors the next reference may be NOTHING (complete); a 33rd distinct valid ancestor reports depth_limit.
- Per-call bounded work and storage, no full DB scan, no recursion, no permission/lock evaluation, no writes.
- A read of the existing chain cannot alone validate a proposed reparenting: the write-side algorithm must consider prospective edges, descendants and a separate durable identity/revision boundary.

## Wizard-only diagnostic

`mullzonepath(#123)` or `mullzonepath(123)` accepts a strict decimal dbref (optional leading #, no name resolution or OBJID input). It returns JSON schema 1:

```json
{"schema":1,"subject":{"dbref":123,"state":"live","kind":"room","created":1262304000},"status":"ok","max_ancestors":32,"ancestors":[{"dbref":124,"state":"live","kind":"thing","created":1262304000},{"dbref":125,"state":"live","kind":"thing","created":1262304000}],"terminal":null}
```

Statuses:

| Status | Meaning |
| --- | --- |
| ok | Complete valid native chain; terminal null |
| invalid_subject | In-range subject slot is not a valid object |
| going_subject | Subject is being removed |
| invalid_reference | Ancestor reference is not a valid object |
| going_reference | Ancestor is being removed |
| invalid_type | Ancestor is not a native zone-capable ROOM/THING or fails a stricter predicate |
| cycle | The terminal reference repeats the subject or an ancestor; no duplicate appended |
| depth_limit | The terminal reference would exceed the maximum of 32 distinct ancestors |

On non-ok statuses the ancestors are diagnostic **only**, and terminal uses the same ref shape as the topology probe. Invalid input returns `#-1 INVALID ZONE SUBJECT`; insufficient buffer returns `#-1 ZONE PATH OUTPUT LIMIT` instead of partial JSON. A mortal cannot call the function. Like the topology probe, creation seconds are provisional identities. Neither diagnostic is a Director transport, a permission grant, an NPC movement decision, a transaction nor an authorization check.

## Flag allocation and subsequent work

At M1.2a, the flag was deliberately unallocated. M1.2b proposes word 3 bit 0x00080000 after reviewing the native layout and conversion mappings; see its separate lifecycle and compatibility contract. Do not expose a flag that changes no permissions or allows uncontrolled conversion.

- Only explicit REGION-flagged live THINGs may serve as geographic ancestors. Rooms can belong to a direct region; nested regions form a tree. A room's Location (dropto) is not membership.
- Validate all write-side pathways, including flag set/unset, @chzone into/out of/within a region, autozone, clone, reparenting subtree depth, destruction/recycle, loads and imports.
- Separate spatial membership from native Enter-lock delegation, ambient zone commands, player entry and HDM inspection. Keep legacy unflagged zone semantics unchanged.
- Later reuse strict validated ancestry for scoped NPC movement, charter lookup and typed MULL changes.

## Tests

The native smoke fixture creates legacy room and thing ancestry, root and malformed arguments, temporarily constructs and clears self/multi-object cycles, verifies the exact depth boundary and rejects non-Wizard access. Cases are chained and individually log verdicts. Local isolated compilation of the actual shared walker and serializer against mock accessors also checks invalid/GOING refs, invalid types and the optional stricter predicate. Those local tests do not substitute for the full interpreter/JIT engine build.
