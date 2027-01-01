# Opt-in Director bridge prototype

This disposable-world experiment lets a deterministic Director request the existing fixed-content bridge through the local Unix socket. It is off by default and is not general model- or manifest-driven creation. It creates one `Unfinished Crossing` room with four directed exits between two existing, exitless non-Limbo rooms. The engine re-resolves both UUIDs and checks current room type, protections and empty exit heads synchronously at commit time. A repeated request against the same two attachments is rejected once their exits exist.

## Development use

Use a disposable test world and a socket directory as described in `read-socket.md`. The server and client must run as the same Unix user. Set **both** flags before starting the engine:

```sh
export MULL_READ_SOCKET=/home/mull/run/read.sock
export MULL_ENABLE_BATCH_PROTOTYPE=1
export MULL_ENABLE_DIRECTOR_WRITES=1
```

The socket otherwise remains read-only. Configuring a writable socket grants any process running as that engine UID the ability to invoke this fixed diagnostic. Separate service identities, configurable roles and a production authorization policy are not implemented. Do not enable it for an untrusted account or a world that is not backed up.

```sh
python3 director/build_bridge.py /home/mull/run/read.sock
python3 director/build_bridge.py /home/mull/run/read.sock --commit
```

The first command only previews. The second re-scans, chooses two rooms with no observed outgoing exits, and submits **one** typed `prototype.bridge.create` request. Selection is advisory: pages are not a snapshot, and an exitless room is not necessarily a frontier. The engine is authoritative and may reject a stale or invalid selection. Names and descriptions remain fixed by the engine; no arbitrary commands, LLM output or manifest content is sent to the engine. The existing `room.region.set` operation remains forbidden over this socket.

A success response includes the new room UUID. Request IDs are for correlation, not persistent idempotency keys. If a connection is lost or a response is invalid, the operation may have committed. The client warns and never retries automatically: inspect the world before deciding what to do. Attachment exit-head checks prevent this exact bridge being created twice while those exits remain, but do not provide durable replay protection if an HDM later changes the world. No audit journal or retry ledger exists yet.

The batch is staged and published as documented in `live-batch-diagnostic.md`. Its limitations still apply: it uses fixed text, appends five objects, scans the full UUID index, does not invoke all normal creation hooks or configured quota rules, and aborts after an unrecoverable post-commit publication failure. Full manifests, arbitrary content, protected fields, multi-attachment layout beyond the fixed bridge, and true asynchronous revision protection remain future work.

## Tests

`bash tools/mull/verify-protocol.sh` checks parsing and reader/editor dispatch. `python3 -m unittest discover -s tests/director -v` checks selection, preview and no automatic retry. On Linux CI, `tools/mull/verify-ipc.py` checks default write denial and `tools/mull/verify-director-bridge.py` runs preview and commit against a live engine, checks replay rejection and player traversal, then restarts and resolves the room UUID. Existing native failure-injection tests continue to exercise storage rollback.
