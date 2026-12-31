import importlib.util
import pathlib
import unittest

root = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("scout", root / "director/scout.py")
scout = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scout)


def ident(n, kind):
    return {"state": "live", "kind": kind, "dbref": n,
            "uuid": f"{n:08x}-0000-4000-8000-000000000000"}


def room(n, region=None):
    zone = {"state": "none", "uuid": None} if region is None else {
        "state": "live", "kind": "thing", "region": True, "uuid": region}
    return {"id": ident(n, "room"), "zone": zone, "zone_parent": None}


def exit_record(n, source, dest):
    return {"id": ident(n, "exit"), "source": ident(source, "room"), "destination": dest}


def page(cursor, top, records):
    end = min(cursor + 8, top)
    return {"schema": 2, "coverage": "sealed", "cursor": cursor,
            "db_top": top, "next": end if end < top else None,
            "records": [r for r in records if cursor <= r["id"]["dbref"] < end]}


class ScoutTest(unittest.TestCase):
    def test_multi_page_plan_selects_region_and_counts_directed_exits(self):
        reg = ident(20, "thing")["uuid"]
        records = [room(0), room(2, reg), room(3, reg), room(8),
                   exit_record(9, 2, {"state": "home", "uuid": None}),
                   exit_record(10, 8, {"state": "unlinked", "uuid": None})]
        seen = []
        def fetch(cursor, limit):
            seen.append(cursor)
            return page(cursor, 16, records)
        scanned, top = scout.collect(fetch, 4)
        result = scout.make_plan(scanned, top)
        self.assertEqual(seen, [0, 8])
        self.assertEqual(result["status"], "needs_review")
        self.assertEqual({a["observed_dbref"] for a in result["attachments"]}, {2, 3})
        self.assertEqual({a["observed_dbref"]: a["observed_outgoing_exits"] for a in result["attachments"]}, {2: 1, 3: 0})
        self.assertEqual(len(result["proposed_connections"]), 4)
        self.assertFalse(result["observation"]["atomic_snapshot"])

    def test_no_two_rooms_yields_no_partial_plan(self):
        result = scout.make_plan([room(0), room(2)], 3)
        self.assertEqual(result["status"], "insufficient_rooms")
        self.assertEqual(result["attachments"], [])
        self.assertEqual(result["proposed_connections"], [])

    def test_rejects_inconsistent_pages_and_bounded_scan(self):
        with self.assertRaisesRegex(scout.ScoutError, "world size changed"):
            scout.collect(lambda c, _: page(c, 16 if c == 0 else 17, []), 4)
        with self.assertRaisesRegex(scout.ScoutError, "exceeds"):
            scout.collect(lambda c, _: page(c, 16, []), 1)
        with self.assertRaisesRegex(scout.ScoutError, "continuation"):
            scout.collect(lambda c, _: {**page(c, 16, []), "next": 0}, 4)
        with self.assertRaisesRegex(scout.ScoutError, "unsealed"):
            scout.collect(lambda c, _: {**page(c, 1, []), "coverage": "unsealed"}, 4)

    def test_rejects_duplicate_or_misplaced_records(self):
        rec = room(2)
        with self.assertRaisesRegex(scout.ScoutError, "duplicate"):
            scout.collect(lambda c, _: page(c, 8, [rec, rec]), 1)
        with self.assertRaisesRegex(scout.ScoutError, "outside"):
            scout.collect(lambda c, _: {**page(c, 8, []), "records": [room(9)]}, 1)

    def test_invalid_endpoint_rejected(self):
        with self.assertRaisesRegex(scout.ScoutError, "endpoint"):
            scout.make_plan([room(2), room(3), {"id": ident(4, "exit")}], 5)


if __name__ == "__main__":
    unittest.main()
