# TinyMULL M1.1: Native topology read probe

Status: merged experimental engine-side proof (PR #8); not the external Director protocol. Both [PR CI](https://github.com/RallyX26/tinymull/actions/runs/52566711445) and [post-merge master CI](https://github.com/RallyX26/tinymull/actions/runs/52585012107) passed. The PR artifacts show five individual successful topology verdicts in both interpreter and JIT lanes.

## Query

`mulltopology(cursor,limit)` is a Wizard-only hardcode function using native object accessors, not a database-file reader. It takes two unsigned decimal integers: cursor (0 through current db_top) and scanned-slot limit (1 through 32). It returns a compact JSON object with schema version 1, cursor, next (exclusive continuation cursor, or null at end), db_top observed on that call, and records. An empty page is not necessarily terminal. Continue until next is null.

Each record has an id reference, direct zone reference, and direct zone's parent reference (or null if the zone is not a live object). Each exit additionally has source and destination. References contain numeric dbref and state; live references also give kind and native creation seconds (null if absent). States are live, none, invalid, going, home, or unlinked (an exit's NOTHING destination). The probe emits only live room and exit records, but valid endpoints and zones may be non-room objects. It does not traverse zone ancestry or invent reverse edges. Room Location is a dropto and is never treated as region membership.

### Illustrative response

```json
{"schema":1,"cursor":120,"next":121,"db_top":200,"records":[{"id":{"dbref":120,"state":"live","kind":"exit","created":1798531200},"zone":{"dbref":-1,"state":"none"},"zone_parent":null,"source":{"dbref":100,"state":"live","kind":"room","created":1798531200},"destination":{"dbref":101,"state":"live","kind":"room","created":1798531200}}]}
```

Invalid arguments produce `#-1 INVALID TOPOLOGY PAGE`. An insufficient output buffer yields `#-1 TOPOLOGY OUTPUT LIMIT` rather than partially serializing JSON. The function bounds work by slots, not assumptions about database density.

## Safety and limitations

- This is a privileged HDM development probe. It must never be exposed as a player-visible map or a generic wizard command endpoint for the Director. It intentionally excludes names, descriptions, contents, lock expressions and other attributes. Physical directed graph data does not imply traversability by a particular character.
- A page is an observation during one engine evaluation, not a transaction spanning multiple pages. Concurrent mutations between calls may change observed objects. Do not use cursors as authorization or proof of freshness.
- Native dbref + creation timestamp is only an identity hint: imports may have no timestamp, and rapid dbref recycling can collide at timestamp granularity. Stable MULL object identities, revision checks and transactional snapshots must be designed before any write boundary.
- Native zone relations are exposed without adding or changing flags, room semantics, permission inheritance, or movement. Issue #3 will define REGION and strict ancestry rules separately.
- Tests exercise directed edges, nested native zones, special links, strict pagination, and a non-Wizard permission denial in the real interpreter and JIT lanes.

The eventual Director/Control integration should expose a typed, authenticated, bounded engine API and a separately scoped player-facing projection, not forward arbitrary softcode expressions.
