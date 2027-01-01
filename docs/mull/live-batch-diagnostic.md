# Opt-in live batch diagnostic

This prototype proves that an engine-owned batch can add a room and four exits to a live world and retain them after restart. It is not the Director manifest materializer or Genesis.

On a disposable development world, set `MULL_ENABLE_BATCH_PROTOTYPE=1` in the server process environment before starting it. As player #1, provide the UUIDs of two distinct existing non-Limbo rooms:

```text
@mullbridge <first-room-uuid>=<second-room-uuid>
```

Each attachment must be a live, modifiable, currently exitless room. The command adds one fixed-content room (`Unfinished Crossing`) and four exits, giving each attachment a `crossing` exit to the new room, and the new room `first return` and `second return` exits. It uses the configured default flags and parent for rooms and exits; created objects are owned by #1. UUIDs are assigned by the engine. With the environment setting missing or unequal to `1`, or when invoked by anyone other than #1, the command is denied. The socket remains read-only unless the separate [Director write prototype](director-bridge.md) is explicitly enabled. Never use this diagnostic as a production world generator.

The engine checks both attachment UUIDs and empty exit heads synchronously, flushes queued attributes, stages an append-only batch of five new objects and their attributes, and persists the batch and both attachment heads in one SQLite transaction. A SQL error or conflict leaves the live object table unchanged. After a successful commit, it publishes all five objects and both exit heads in the engine thread, invalidates name and routing caches, rebuilds and checks the UUID index, then invokes `local_data_create` and registered `data_create` callbacks. The diagnostic deliberately does **not** call `create_obj`'s private `update_newobjects` or master-room `ACREATE` routines, and it does not yet match all configurable economics, quotas, audit or creation-hook behavior. Callbacks occur after commit and cannot cause it to roll back. The identity audit scans the complete world, so this diagnostic is not suitable for large or busy worlds.

If publishing the already-committed batch fails, the process aborts rather than continue with a split database and object table; the database can be loaded on restart. Persistence follows the existing SQLite WAL/synchronous policy and is not a new power-loss guarantee. This operation does not accept arbitrary text or manifests and does not protect concurrent asynchronous plans: it evaluates current empty attachment state at the moment #1 invokes it. General expansion requires fresh topology revisions, manifest validation in the engine, configurable region and protection policies, an authenticated mutation endpoint, and safe retry/audit semantics.

`python3 tools/mull/verify-live-batch.py` uses a disposable world to verify the disabled-by-default and player permission gates, injected failure and zero-row conflict rollback, immediate player traversal, UUID resolution, and persistence and traversal after restart. Both engine configurations run this test in CI.
