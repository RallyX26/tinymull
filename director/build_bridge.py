#!/usr/bin/env python3
"""Choose two empty attachment rooms and optionally request a test bridge."""
import argparse
from collections import Counter
import json
import sys
import uuid

import scout


def select_empty(records, db_top):
    outgoing = Counter()
    for record in records:
        if record["id"]["kind"] == "exit":
            source = scout.live_room(record.get("source"))
            if source: outgoing[source] += 1
    eligible = [record for record in records if record["id"]["kind"] != "room" or
                outgoing[record["id"]["uuid"]] == 0]
    return scout.make_plan(eligible, db_top)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("socket")
    parser.add_argument("--max-pages", type=int, default=128)
    parser.add_argument("--commit", action="store_true", help="request the fixed bridge; otherwise only show a plan")
    args = parser.parse_args()
    submitted = False
    try:
        records, top = scout.collect(lambda cursor, limit: scout.request(args.socket, "topology.page", cursor=cursor, limit=limit), args.max_pages)
        plan = select_empty(records, top)
        if plan["status"] != "needs_review":
            raise scout.ScoutError("two currently exitless non-Limbo rooms were not found")
        # The old scout sketch is 3 rooms; this diagnostic deliberately
        # creates one fixed room with four directed exits instead.
        attachments = [a["room_uuid"] for a in plan["attachments"]]
        result = {"schema": 1, "kind": "fixed_bridge", "status": "preview",
                  "attachments": attachments,
                  "warning": "non-atomic observation; engine must revalidate; fixed diagnostic content"}
        if args.commit:
            submitted = True
            data = scout.request(args.socket, "prototype.bridge.create", first=attachments[0], second=attachments[1])
            if not isinstance(data, dict) or set(data) != {"room_uuid"}:
                raise scout.ScoutError("invalid creation response")
            value = data["room_uuid"]
            try:
                parsed = uuid.UUID(value)
            except (ValueError, TypeError, AttributeError):
                raise scout.ScoutError("invalid created room UUID") from None
            if str(parsed) != value or parsed.version != 4 or parsed.variant != uuid.RFC_4122:
                raise scout.ScoutError("invalid created room UUID")
            result.update(status="committed", room_uuid=value)
        print(json.dumps(result, indent=2))
        return 0
    except scout.ScoutError as exc:
        print(f"director-bridge: {exc}", file=sys.stderr)
        if submitted:
            print("The request may have committed; inspect the world before retrying.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
