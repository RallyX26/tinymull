#!/usr/bin/env python3
"""Read TinyMULL topology pages or a room revision through the local socket."""
import argparse
import json
import socket
import sys
import uuid

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("socket", help="absolute path to the configured Unix socket")
sub = parser.add_subparsers(dest="operation", required=True)
page = sub.add_parser("topology")
page.add_argument("--cursor", type=int, default=0)
page.add_argument("--limit", type=int, default=8)
room = sub.add_parser("revision")
room.add_argument("room", help="canonical room UUID")
args = parser.parse_args()
request = {"v": 1, "id": str(uuid.uuid4())}
if args.operation == "topology":
    request.update(op="topology.page", cursor=args.cursor, limit=args.limit)
else:
    request.update(op="room.revision", room=args.room)
try:
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
        conn.settimeout(20)
        conn.connect(args.socket)
        conn.sendall(json.dumps(request, separators=(",", ":")).encode("ascii") + b"\n")
        chunks = bytearray()
        while not chunks.endswith(b"\n"):
            data = conn.recv(4096)
            if not data or len(chunks) + len(data) > 32769:
                raise ValueError("incomplete or oversized response")
            chunks.extend(data)
    reply = json.loads(chunks)
    if reply.get("id") != request["id"] or reply.get("v") != 1:
        raise ValueError("response correlation failed")
    print(json.dumps(reply, indent=2))
    sys.exit(0 if reply.get("status") == "ok" else 1)
except (OSError, ValueError) as exc:
    print(f"mull-read: {exc}", file=sys.stderr)
    sys.exit(1)
