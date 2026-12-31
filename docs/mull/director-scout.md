# Director scout: read-only expansion sketch

This first Director prototype scans the real engine topology through the local read-only socket and prints a deterministic JSON sketch for an HDM to review. It has no model, provider credentials, database access, write operation, in-game command evaluation or persistent job state. It does not create rooms or submit the sketch for commit.

```sh
python3 director/scout.py /home/mull/run/read.sock
python3 director/scout.py /home/mull/run/read.sock --max-pages 256
```

The scan uses schema-2 pages of eight database slots, including empty pages; it requires sealed identities, checks pagination and rejects duplicate or noncanonical IDs. It aborts when the observed database size changes or when the page cap is exceeded, instead of producing a partial plan. The default cap is 128 pages (1024 slots) and may be increased to 1024 pages. Each page uses one connection, so with the current one-second socket scheduler a large scan may take several minutes.

The sketch excludes Limbo, ranks rooms by observed outgoing exits (including HOME and unlinked exits), prefers a pair in the same REGION, and proposes a simple three-room chain touching both. Connections are *undirected planning concepts*, not actual exits: names, directionality, locks, descriptions, room classifications, and permissions are unspecified. If there are fewer than two non-Limbo rooms, it reports `insufficient_rooms` and returns no partial plan. No one-entrance cave exception is inferred.

A low exit count does **not** identify a safe frontier, and a shared REGION does not imply proximity or thematic suitability. Existing exits can be locked, one-way or invalid. Paginated topology is not an atomic snapshot: equal `db_top` does not rule out room or exit changes during the scan, and the world may change after it. Treat every attachment as provisional, require HDM review and fresh validation before any future materialization, and do not attempt to commit this JSON. Room identities in this sketch are UUIDs; dbrefs are included only as observational diagnostics.

`python3 -m unittest discover -s tests/director -v` tests paging, change detection, bounds, directed exit counts and deterministic candidate selection. On Linux, `tools/mull/verify-ipc.py` also invokes the scout against a live disposable engine and confirms it does not add rooms.
