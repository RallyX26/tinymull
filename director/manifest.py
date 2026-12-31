#!/usr/bin/env python3
"""Create or validate a review-only TinyMULL expansion manifest."""
import argparse
import json
from pathlib import Path
import re
import sys
import uuid
from collections import defaultdict, deque

MAX_BYTES = 65536
MAX_ROOMS = 32
MAX_EXITS = 128
LOCAL_ID = re.compile(r"^[a-z][a-z0-9-]{0,31}$")


class ManifestError(ValueError):
    pass


def require(condition, reason):
    if not condition:
        raise ManifestError(reason)


def canonical_uuid(value):
    try:
        parsed = uuid.UUID(value)
    except (ValueError, TypeError, AttributeError):
        return False
    return str(parsed) == value and parsed.version == 4 and parsed.variant == uuid.RFC_4122


def text_field(value, max_len):
    return (isinstance(value, str) and 1 <= len(value) <= max_len and
            bool(value.strip()) and all(ord(c) >= 32 and ord(c) != 127 for c in value))


def validate(manifest):
    require(isinstance(manifest, dict), "manifest must be an object")
    require(set(manifest) == {"schema", "kind", "status", "theme", "attachments", "rooms", "exits"}, "invalid manifest fields")
    require(type(manifest["schema"]) is int and manifest["schema"] == 1, "unsupported schema")
    require(manifest["kind"] == "expansion" and manifest["status"] == "review_only", "manifest must be review-only")
    require(text_field(manifest["theme"], 120), "invalid theme")
    attachments, rooms, exits = manifest["attachments"], manifest["rooms"], manifest["exits"]
    require(isinstance(attachments, list) and len(attachments) == 2, "exactly two attachments required")
    require(all(canonical_uuid(value) for value in attachments) and len(set(attachments)) == 2, "attachments must be distinct canonical UUIDs")
    require(isinstance(rooms, list) and 1 <= len(rooms) <= MAX_ROOMS, "invalid room count")
    room_ids = set()
    for room in rooms:
        require(isinstance(room, dict) and set(room) == {"id", "name", "description"}, "invalid room fields")
        local_id = room["id"]
        require(isinstance(local_id, str) and LOCAL_ID.fullmatch(local_id) and local_id not in room_ids, "invalid or duplicate room id")
        require(text_field(room["name"], 80) and text_field(room["description"], 1000), "invalid room text")
        room_ids.add(local_id)
    require(isinstance(exits, list) and 1 <= len(exits) <= MAX_EXITS, "invalid exit count")
    valid_refs = {"new:" + name for name in room_ids} | {"existing:" + ident for ident in attachments}
    links = set()
    names = set()
    neighbors = defaultdict(set)
    for edge in exits:
        require(isinstance(edge, dict) and set(edge) == {"from", "to", "name"}, "invalid exit fields")
        src, dst, name = edge["from"], edge["to"], edge["name"]
        require(isinstance(src, str) and isinstance(dst, str) and src in valid_refs and dst in valid_refs and src != dst, "invalid exit endpoints")
        require(src.startswith("new:") or dst.startswith("new:"), "existing rooms may not be linked to each other")
        require(text_field(name, 80) and ";" not in name, "invalid exit name")
        require((src, dst) not in links and (src, name.casefold()) not in names, "duplicate exit or name")
        links.add((src, dst)); names.add((src, name.casefold()))
        neighbors[src].add(dst); neighbors[dst].add(src)
    require(all((dst, src) in links for src, dst in links), "each exit must have an explicit reverse")
    require(all(len(neighbors["new:" + local]) <= 3 for local in room_ids), "new room has too many neighboring rooms")
    start = "existing:" + attachments[0]
    visited = {start}; queue = deque([start])
    while queue:
        for nxt in neighbors[queue.popleft()]:
            if nxt not in visited:
                visited.add(nxt); queue.append(nxt)
    require(visited == valid_refs, "all new rooms and both attachments must be connected")
    return manifest


def from_sketch(sketch, theme):
    require(isinstance(sketch, dict) and sketch.get("schema") == 1 and sketch.get("kind") == "review_only_expansion_sketch" and sketch.get("status") == "needs_review", "a reviewable scout sketch is required")
    require(text_field(theme, 120), "invalid theme")
    attachments = sketch.get("attachments")
    require(isinstance(attachments, list) and len(attachments) == 2, "sketch needs two attachments")
    require(all(isinstance(a, dict) for a in attachments), "invalid sketch attachments")
    attachments = [a.get("room_uuid") for a in attachments]
    require(all(canonical_uuid(a) for a in attachments) and len(set(attachments)) == 2, "invalid sketch attachment IDs")
    refs = ["existing:" + attachments[0], "new:entry", "new:center", "new:far", "existing:" + attachments[1]]
    names = [("path to entry", "path back"), ("path to center", "path to entry"),
             ("path to far end", "path to center"), ("path onward", "path back")]
    exits = []
    for i, (forward, reverse) in enumerate(names):
        exits.append({"from": refs[i], "to": refs[i + 1], "name": forward})
        exits.append({"from": refs[i + 1], "to": refs[i], "name": reverse})
    # These are deliberately neutral placeholders, not model-generated canon.
    rooms = [{"id": "entry", "name": "Unfinished Entry", "description": "A provisional entry to an area awaiting human or model-authored detail."},
             {"id": "center", "name": "Unfinished Passage", "description": "A provisional passage linking the two sides of an unfinished area."},
             {"id": "far", "name": "Unfinished Far End", "description": "A provisional route toward the far side of an unfinished area."}]
    return validate({"schema": 1, "kind": "expansion", "status": "review_only", "theme": theme,
                     "attachments": attachments, "rooms": rooms, "exits": exits})


def read_json(path):
    try:
        with Path(path).open("rb") as stream:
            data = stream.read(MAX_BYTES + 1)
        require(len(data) <= MAX_BYTES, "input exceeds size limit")
        return json.loads(data, object_pairs_hook=unique_object)
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ManifestError(f"cannot read JSON: {exc}") from exc


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON key")
        result[key] = value
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest="command", required=True)
    make = subs.add_parser("from-sketch")
    make.add_argument("sketch")
    make.add_argument("--theme", required=True)
    check = subs.add_parser("validate")
    check.add_argument("manifest")
    args = parser.parse_args()
    try:
        if args.command == "from-sketch":
            print(json.dumps(from_sketch(read_json(args.sketch), args.theme), indent=2))
        else:
            validate(read_json(args.manifest))
            print("Valid review-only expansion manifest. World state was not checked.")
    except ManifestError as exc:
        print(f"director-manifest: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
