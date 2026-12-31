#!/usr/bin/env python3
"""Produce a review-only, deterministic expansion sketch from live topology."""
import argparse
import json
import socket
import sys
import uuid
from collections import Counter

MAX_RESPONSE = 32768


class ScoutError(Exception):
    pass


def request(path, operation, **fields):
    request_id = str(uuid.uuid4())
    payload = {"v": 1, "id": request_id, "op": operation, **fields}
    frame = json.dumps(payload, separators=(",", ":")).encode("ascii") + b"\n"
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
            conn.settimeout(20)
            conn.connect(path)
            conn.sendall(frame)
            data = bytearray()
            while not data.endswith(b"\n"):
                chunk = conn.recv(4096)
                if not chunk or len(data) + len(chunk) > MAX_RESPONSE + 1:
                    raise ScoutError("incomplete or oversized engine response")
                data.extend(chunk)
        result = json.loads(data)
    except (OSError, ValueError) as exc:
        raise ScoutError(f"engine request failed: {exc}") from exc
    if not isinstance(result, dict) or result.get("v") != 1 or result.get("id") != request_id:
        raise ScoutError("engine response did not match the request")
    if result.get("status") != "ok":
        raise ScoutError(f"engine rejected {operation}: {result.get('status', 'invalid response')}")
    return result.get("data")


def collect(fetch, max_pages):
    """Read a bounded, paginated observation; it is not an atomic snapshot."""
    if not 1 <= max_pages <= 1024:
        raise ScoutError("max-pages must be between 1 and 1024")
    cursor = 0
    expected_top = None
    records = []
    ids = set()
    for _ in range(max_pages):
        page = fetch(cursor, 8)
        if not isinstance(page, dict) or page.get("schema") != 2 or page.get("coverage") != "sealed":
            raise ScoutError("invalid or unsealed topology page")
        top = page.get("db_top")
        if type(top) is not int or top < 0 or page.get("cursor") != cursor or cursor > top:
            raise ScoutError("invalid topology cursor or database size")
        if expected_top is None:
            expected_top = top
        elif top != expected_top:
            raise ScoutError("world size changed during scan; retry")
        chunk = page.get("records")
        if not isinstance(chunk, list) or len(chunk) > 8:
            raise ScoutError("invalid topology records")
        for rec in chunk:
            if not isinstance(rec, dict) or not isinstance(rec.get("id"), dict):
                raise ScoutError("invalid topology record")
            obj = rec["id"]
            value = obj.get("uuid")
            try:
                parsed = uuid.UUID(value)
            except (ValueError, TypeError, AttributeError):
                raise ScoutError("record has invalid UUID") from None
            if str(parsed) != value or parsed.version != 4 or parsed.variant != uuid.RFC_4122 or value in ids:
                raise ScoutError("record has duplicate or noncanonical UUID")
            if obj.get("state") != "live" or obj.get("kind") not in ("room", "exit", "thing"):
                raise ScoutError("invalid record identity")
            if type(obj.get("dbref")) is not int or not cursor <= obj["dbref"] < min(cursor + 8, top):
                raise ScoutError("record outside scanned page")
            ids.add(value)
            records.append(rec)
        nxt = page.get("next")
        end = min(cursor + 8, top)
        if nxt is None:
            if end != top:
                raise ScoutError("topology ended before final page")
            return records, top
        if type(nxt) is not int or nxt != end or nxt >= top:
            raise ScoutError("invalid topology continuation")
        cursor = nxt
    raise ScoutError(f"world exceeds {max_pages} pages; increase --max-pages and retry")


def live_room(ref):
    if not isinstance(ref, dict):
        raise ScoutError("invalid exit endpoint")
    if ref.get("state") != "live":
        return None
    return ref.get("uuid") if ref.get("kind") == "room" else None


def make_plan(records, db_top):
    """Build an illustrative graph, with all creative content left for review."""
    rooms = {r["id"]["uuid"]: r for r in records if r["id"]["kind"] == "room" and r["id"]["dbref"] != 0}
    exits = [r for r in records if r["id"]["kind"] == "exit"]
    # Any live outgoing exit counts, including HOME, unlinked and unknown
    # destinations; those may still carry gameplay semantics.
    outgoing = Counter()
    for e in exits:
        src = live_room(e.get("source"))
        if src in rooms:
            outgoing[src] += 1
    ranked = sorted(rooms, key=lambda obj: (outgoing[obj], rooms[obj]["id"]["dbref"], obj))
    # Prefer two rooms with the same direct region if possible, without
    # claiming that the region is known or safe to extend.
    pair = None
    first_in_region = {}
    for obj in ranked:
        zone = rooms[obj].get("zone")
        if not isinstance(zone, dict):
            raise ScoutError("invalid room zone")
        key = zone.get("uuid")
        if zone.get("state") == "live" and zone.get("region") is True and isinstance(key, str):
            if key in first_in_region:
                pair = (first_in_region[key], obj)
                break
            first_in_region[key] = obj
    if pair is None and len(ranked) >= 2:
        pair = (ranked[0], ranked[1])
    attachments = [] if pair is None else [
        {"room_uuid": obj, "observed_dbref": rooms[obj]["id"]["dbref"],
         "observed_outgoing_exits": outgoing[obj]} for obj in pair
    ]
    # Links express intent only. Names, directions, locks, reciprocal exit
    # rules, descriptions and thematic appropriateness require HDM review.
    return {
        "schema": 1, "kind": "review_only_expansion_sketch",
        "observation": {"db_top": db_top, "rooms": len(rooms), "exits": len(exits),
                        "atomic_snapshot": False},
        "status": "needs_review" if attachments else "insufficient_rooms",
        "limitations": ["topology may change during or after the scan",
                        "outgoing exit count does not establish a frontier or traversability",
                        "room descriptions, permissions, locks and HDM protections were not inspected",
                        "no room, exit or region has been created"],
        "attachments": attachments,
        "proposed_rooms": ([{"local_id": "new-1"}, {"local_id": "new-2"}, {"local_id": "new-3"}]
                           if attachments else []),
        "proposed_connections": ([{"from": f"existing:{pair[0]}", "to": "new-1"},
                                  {"from": "new-1", "to": "new-2"},
                                  {"from": "new-2", "to": "new-3"},
                                  {"from": "new-3", "to": f"existing:{pair[1]}"}]
                                 if attachments else []),
        "connection_semantics": "undirected concept for review; directed exits and names are unspecified"
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("socket", help="TinyMULL read-only Unix socket")
    parser.add_argument("--max-pages", type=int, default=128,
                        help="maximum pages to scan (1–1024, default 128)")
    args = parser.parse_args()
    try:
        records, top = collect(lambda cursor, limit: request(args.socket, "topology.page", cursor=cursor, limit=limit),
                               args.max_pages)
        print(json.dumps(make_plan(records, top), indent=2))
    except ScoutError as exc:
        print(f"director-scout: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
