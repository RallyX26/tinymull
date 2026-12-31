import copy
import importlib.util
import json
import pathlib
import tempfile
import unittest

root = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("manifest", root / "director/manifest.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
A = "10000000-0000-4000-8000-000000000001"
B = "20000000-0000-4000-8000-000000000002"
SKETCH = {"schema": 1, "kind": "review_only_expansion_sketch", "status": "needs_review",
          "attachments": [{"room_uuid": A}, {"room_uuid": B}]}


class ManifestTest(unittest.TestCase):
    def setUp(self):
        self.manifest = module.from_sketch(SKETCH, "A ruined station")

    def test_complete_round_trip_and_bidirectional_links(self):
        self.assertEqual(self.manifest["status"], "review_only")
        self.assertEqual(len(self.manifest["rooms"]), 3)
        self.assertEqual(len(self.manifest["exits"]), 8)
        self.assertEqual(module.validate(json.loads(json.dumps(self.manifest))), self.manifest)
        self.assertEqual(self.manifest["attachments"], [A, B])

    def test_sketch_without_two_distinct_uuids_rejected(self):
        for ids in ([], [{"room_uuid": A}], [{"room_uuid": A}, {"room_uuid": A}],
                    [{"room_uuid": A}, {"room_uuid": "bad"}]):
            with self.subTest(ids=ids), self.assertRaises(module.ManifestError):
                module.from_sketch({**SKETCH, "attachments": ids}, "station")
        with self.assertRaises(module.ManifestError):
            module.from_sketch({**SKETCH, "status": "insufficient_rooms"}, "station")

    def test_reject_missing_reverse_and_bad_or_external_endpoint(self):
        broken = copy.deepcopy(self.manifest); broken["exits"].pop()
        with self.assertRaisesRegex(module.ManifestError, "explicit reverse"):
            module.validate(broken)
        broken = copy.deepcopy(self.manifest); broken["exits"][0]["to"] = "new:unknown"
        with self.assertRaisesRegex(module.ManifestError, "endpoints"):
            module.validate(broken)
        broken = copy.deepcopy(self.manifest); broken["exits"][0]["to"] = "existing:" + B
        with self.assertRaisesRegex(module.ManifestError, "existing rooms"):
            module.validate(broken)

    def test_reject_disconnected_graph(self):
        broken = copy.deepcopy(self.manifest)
        broken["rooms"].append({"id": "isolated", "name": "Room", "description": "A place."})
        with self.assertRaisesRegex(module.ManifestError, "connected"):
            module.validate(broken)

    def test_reject_duplicate_rooms_and_exit_names(self):
        broken = copy.deepcopy(self.manifest); broken["rooms"].append(copy.deepcopy(broken["rooms"][0]))
        with self.assertRaisesRegex(module.ManifestError, "duplicate room"):
            module.validate(broken)
        broken = copy.deepcopy(self.manifest); broken["exits"].append(copy.deepcopy(broken["exits"][0]))
        with self.assertRaisesRegex(module.ManifestError, "duplicate exit"):
            module.validate(broken)

    def test_invalid_text_and_extra_fields(self):
        for val in ("", "  ", "bad\nname", "x" * 81):
            broken = copy.deepcopy(self.manifest); broken["rooms"][0]["name"] = val
            with self.subTest(val=val), self.assertRaises(module.ManifestError): module.validate(broken)
        broken = copy.deepcopy(self.manifest); broken["rooms"][0]["command"] = "@dig"
        with self.assertRaisesRegex(module.ManifestError, "room fields"):
            module.validate(broken)

    def test_json_duplicate_key_and_large_input(self):
        with tempfile.TemporaryDirectory() as d:
            p = pathlib.Path(d) / "manifest.json"
            p.write_text('{"schema":1,"schema":2}')
            with self.assertRaisesRegex(module.ManifestError, "duplicate JSON"):
                module.read_json(p)
            p.write_bytes(b" " * (module.MAX_BYTES + 1))
            with self.assertRaisesRegex(module.ManifestError, "size limit"):
                module.read_json(p)

    def test_reject_high_degree_grid(self):
        broken = copy.deepcopy(self.manifest)
        for number in range(3):
            room = "branch-" + str(number)
            broken["rooms"].append({"id": room, "name": "Branch", "description": "A branching way."})
            broken["exits"].extend([{"from": "new:center", "to": "new:" + room, "name": "branch " + str(number)},
                                    {"from": "new:" + room, "to": "new:center", "name": "back"}])
        with self.assertRaisesRegex(module.ManifestError, "too many"):
            module.validate(broken)


if __name__ == "__main__":
    unittest.main()
