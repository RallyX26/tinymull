# Review-only expansion manifests

This increment converts a Director scout sketch into a concrete, machine-checkable expansion proposal: a theme, existing room UUIDs, new rooms with names and descriptions, and explicit directed exits in both directions. It remains **review-only**. There is no engine mutation or model call in this increment.

```sh
python3 director/scout.py /home/mull/run/read.sock > sketch.json
python3 director/manifest.py from-sketch sketch.json --theme "Abandoned station" > manifest.json
python3 director/manifest.py validate manifest.json
```

The generator uses three deliberately neutral, unfinished room descriptions and ordinary non-cardinal exit names. The theme is recorded as an instruction for later creative work; it is not yet used to generate prose. Names and descriptions are data, never commands. The manifest validator rejects unknown or duplicate fields, oversized input, invalid UUIDs, reused IDs and exit names, malformed text, missing explicit reverse exits, isolated rooms, links directly between two existing rooms, and a new room with more than three neighboring rooms. Both existing attachments and every new room must be connected. An existing room UUID occurs only as an attachment and is not a capability. The current prototype always requires two distinct attachment points; planned single-entrance exceptions need explicit world policy before implementation.

Validation is local structural validation only. It does not query the engine, reserve attachments, check current exit names, locks, region policies, HDM protection, cost, permissions, or whether the live world has changed. Scout pagination is not an atomic snapshot. Neither a valid manifest nor an HDM review authorizes an engine change. Never send model-supplied text to a command interpreter.

## Next step: engine-owned materialization

`create_obj()` changes the freelist and `db[]`, writes identity attributes through a cache flush and opens its own SQLite transaction per object. `open_exit()` also changes existing room exit chains, notifies and emits module callbacks. Simply wrapping those functions in `BEGIN`/`ROLLBACK` would not provide an atomic multi-object operation: state, caches, attributes and side effects can outlive a failed SQL transaction, and nested transactions fail. A first materializer must stage and validate the complete batch; preserve or restore live state, identity index, attribute cache and freelist on all failure paths; commit records and relationships consistently; update routing and emit callbacks after commit; and guard both attachment identities and topology against concurrent HDM edits. The new storage-only `CommitStagedBatch` primitive tests atomic append, attachment identity/exit-head checks, and rollback, but it does not validate game rules or update the live engine. Attachment identity and exit-head checks alone do not catch an edit that is later reversed (ABA), or changes to descriptions, locks or permissions. Callers must add appropriate revisions and revalidate all game rules. The primitive must not be called against a running world until the caller implements consistent in-memory publication and cache/identity/routing handling. This must be proved on a disposable real engine with restart, conflict and injected mid-batch failure tests before exposing it externally. Multi-object creation is not implemented here.

`python3 -m unittest discover -s tests/director -v` exercises manifest and scout checks. Linux CI also creates a real two-room world, scans it over IPC, creates and validates a manifest, and checks that no rooms were added.

An [opt-in live batch diagnostic](live-batch-diagnostic.md) now demonstrates a fixed room and four exits with two empty attachments. It is not a manifest materializer and does not remove the remaining validation and integration requirements above.
