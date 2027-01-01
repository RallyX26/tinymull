import importlib.util
import pathlib
import sys
import unittest
from unittest import mock

root = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / "director"))
spec = importlib.util.spec_from_file_location("bridge", root / "director/build_bridge.py")
bridge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)


def ident(n, kind):
    return {"state": "live", "kind": kind, "dbref": n,
            "uuid": f"{n:08x}-0000-4000-8000-000000000000"}


def room(n):
    return {"id": ident(n, "room"), "zone": {"state": "none", "uuid": None}}


class BridgeTest(unittest.TestCase):
    def test_selects_only_rooms_without_outgoing_exits(self):
        records = [room(0), room(1), room(2), room(3),
                   {"id": ident(4, "exit"), "source": ident(1, "room"),
                    "destination": {"state": "unlinked", "uuid": None}}]
        plan = bridge.select_empty(records, 5)
        self.assertEqual({a["observed_dbref"] for a in plan["attachments"]}, {2, 3})

    def test_preview_does_not_send_mutation(self):
        records = [room(1), room(2)]
        with mock.patch.object(bridge.scout, "collect", return_value=(records, 3)), \
             mock.patch.object(bridge.scout, "request") as request, \
             mock.patch.object(sys, "argv", ["build_bridge.py", "/tmp/socket"]):
            self.assertEqual(bridge.main(), 0)
            request.assert_not_called()

    def test_commit_sends_one_request_and_no_retry(self):
        records = [room(1), room(2)]
        with mock.patch.object(bridge.scout, "collect", return_value=(records, 3)), \
             mock.patch.object(bridge.scout, "request", side_effect=bridge.scout.ScoutError("timeout")) as request, \
             mock.patch.object(sys, "argv", ["build_bridge.py", "/tmp/socket", "--commit"]):
            self.assertEqual(bridge.main(), 1)
            request.assert_called_once()
            self.assertEqual(request.call_args.args[1], "prototype.bridge.create")


if __name__ == "__main__":
    unittest.main()
