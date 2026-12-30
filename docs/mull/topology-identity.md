# M1.3b2 — identity-aware read boundary

Status: merged in PR #14 after CI run #20 passed both engine lanes. M1.3b1 merged in PR #13.

## Native probes

- `mulltopology2(cursor,limit)` is Wizard-only. It requires sealed identity coverage. Schema 2 returns `schema:2`, `coverage:"sealed"`, cursor, next, observed db_top and records. Cursor is 0 through db_top, limit 1 through 8 scanned slots (conservative bound for larger records); empty pages may have continuation. Original `mulltopology` schema 1 is unchanged, including the 32-slot budget and room/exit-only projection.
- Schema 2 includes live rooms, exits and REGION objects (flagged things), so region boundaries and parents can be represented as independent records. Every live reference (id, zone, zone_parent when present, source and destination for exits) carries a canonical `uuid` string in addition to existing dbref, state, kind, region and created fields. Nonlive/sentinel references carry `uuid:null`; zone_parent is null when there is no live direct zone. Directed exits remain physical edges, not proof of traversability.
- `mullref(uuid)` is Wizard-only, requires sealed coverage and strictly canonical lowercase UUIDv4 syntax. Returns the current `#dbref` only when the indexed object is live and its native UUID still matches. Invalid syntax returns `#-1 INVALID MULL ID`; unknown, retired, going or inconsistent index entries return `#-1 MULL ID NOT FOUND`. The UUID-to-dbref map replaces the allocation collision set; it is rebuilt only after the complete startup or seal audit succeeds and maintained on allocation/teardown. No linear lookup scans.
- Both new probes refuse unsealed/invalid coverage with `#-1 MULL IDENTITY NOT SEALED`. Schema 2 fails the whole page with `#-1 INVALID MULL ID` if a supposedly live reference cannot be verified; it never emits a partial page or assigns an ID. The existing output limit still applies.

## Limits

The native Wizard-only functions are engineering probes, **not** the external Director protocol. UUIDs are not capabilities; plain dbrefs can still be recycled, and clients must retain the UUID, not treat a resolved dbref as durable. Multi-page reads are not snapshots, the marker does not express a world-instance/restore epoch, and no revision check or write authorization exists yet. Region/zone browser schema 1 remains unchanged. No object descriptions, arbitrary attributes, locks, player secrets, inventory or mutation APIs are exposed.

## Acceptance

Real-engine fixture checks schema 1 compatibility, schema 2 room/REGION identity, region links, directed endpoints, HOME/unlinked sentinels, empty and terminal pages, strict limit, reverse lookup across player and room types, invalid/unknown/retired UUID, recycled slot, warm reload, and explicit seal gating. Existing mortal smoke probe checks all three topology/lookup entry points deny access. Both JIT and interpreter runs must pass before merge. Isolated C++ primitive/serialization checks alone are not sufficient.
