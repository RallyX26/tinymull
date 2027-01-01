# Read-only local socket prototype

This optional Linux prototype exposes `topology.page` and `room.revision` to the same Unix user running TinyMULL. It has no network listener or LLM dependency. It is read-only by default; a separate explicitly enabled [development-only bridge operation](director-bridge.md) is available. It invokes the native engine's read functions on the serialized scheduler thread; it does not log in as a Wizard or evaluate a command. The existing Wizard topology function uses the same serializer and retains its permission check.

## Starting

Create an absolute, canonical directory owned by the engine's Unix user with mode 0700, and choose an unused socket filename inside it. For example:

```sh
mkdir -m 700 /home/mull/run
export MULL_READ_SOCKET=/home/mull/run/read.sock
# Start the server normally in this environment.
```

The endpoint is disabled unless `MULL_READ_SOCKET` is set. An unsafe directory, existing path or bind failure causes startup to fail. The endpoint uses a 0600 socket and authenticates peers with Linux `SO_PEERCRED`, requiring the peer's UID to equal the engine's effective UID. This is an intentionally limited first prototype: separate Director and Control service accounts, group mapping, container UID mapping and non-Linux transports are not implemented. Use it only where processes sharing the engine account are trusted. The protected directory's ancestors must also be controlled by trusted users.

The engine accepts one connection at a time, serves one LF-terminated request per connection, and closes the connection after its response. It uses nonblocking I/O and a 15-second connection deadline, with a one-second scheduler interval. Requests are limited to 1024 bytes and responses to 32768 bytes before the newline. Idle or partial clients can delay another client for up to the deadline; this is a development interface, not a high-concurrency service. An oversized request is disconnected. No socket is removed on startup; shutdown removes only the socket inode created by this process. If the process crashes, an operator must inspect and remove the stale socket before restart.

```sh
python3 tools/mull/mull-read.py /home/mull/run/read.sock topology
python3 tools/mull/mull-read.py /home/mull/run/read.sock revision ROOM-UUID
```

The client reports structured v1 JSON and uses one connection per request. The topology is paginated and is not an atomic world snapshot. Player data, descriptions and arbitrary attributes are not exposed. Revision tokens change after restart and apply only to direct room region membership.

## Verification

`python3 tools/mull/verify-ipc.py` launches a disposable real engine, checks actual topology/revision requests, malformed input and denied writes, exercises the client and confirms shutdown cleanup. The test runs in Linux CI alongside existing protocol and native database gates. Failure to create Unix sockets due to an execution sandbox must be distinguished from a test pass.
