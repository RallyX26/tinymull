#!/usr/bin/env python3
"""Exercise the real engine and local read socket in disposable worlds."""
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
import uuid

root = Path(__file__).resolve().parents[2]
bin_dir = root / "mux/game/bin"
with tempfile.TemporaryDirectory(prefix="mull-ipc-") as temp:
    work = Path(temp)
    os.chmod(work, 0o700)
    for name in ("ids.d", "logs", "text"):
        (work / name).mkdir()
    (work / "bin").symlink_to(bin_dir)
    for name in ("alias.conf", "compat.conf"):
        shutil.copy(root / "mux/game" / name, work / name)
    (work / "ids.conf").write_text('''input_database ids.d/ids.db
output_database ids.d/ids.db.new
crash_database ids.d/ids.db.CRASH
mail_database ids.d/mail.db
comsys_database ids.d/comsys.db
port 2860
mud_name IpcTest
include alias.conf
include compat.conf
''')
    # An existing path and an overly permissive directory must both fail
    # closed without unlinking an unrelated file.
    occupied = work / "occupied"
    occupied.write_text("do not remove")
    unsafe = work / "unsafe"
    unsafe.mkdir(mode=0o755)
    for rejected in (occupied, unsafe / "read.sock"):
        bad_env = os.environ.copy()
        bad_env.update(MULL_READ_SOCKET=str(rejected), LD_LIBRARY_PATH=str(bin_dir))
        bad = subprocess.run([str(bin_dir / "muxscript"), "-g", ".", "-c", "ids.conf"],
                             cwd=work, env=bad_env, input=b"", stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, timeout=30)
        assert bad.returncode != 0 and b"MULL read socket:" in bad.stdout, bad.stdout
        assert occupied.read_text() == "do not remove"
    path = work / "read.sock"
    env = os.environ.copy()
    env.pop("MULL_ENABLE_DIRECTOR_WRITES", None)
    env.pop("MULL_ENABLE_BATCH_PROTOTYPE", None)
    env.update(MULL_READ_SOCKET=str(path), LD_LIBRARY_PATH=str(bin_dir))
    with (work / "engine.log").open("w+") as log:
        proc = subprocess.Popen([str(bin_dir / "muxscript"), "-g", ".", "-c", "ids.conf"],
                                cwd=work, env=env, stdin=subprocess.PIPE,
                                stdout=log, stderr=subprocess.STDOUT)
        try:
            until = time.monotonic() + 30
            while not path.exists():
                if proc.poll() is not None or time.monotonic() > until:
                    log.flush(); log.seek(0)
                    raise AssertionError("engine failed to create socket: " + log.read())
                time.sleep(0.05)
            def request(payload):
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
                    conn.settimeout(20)
                    conn.connect(str(path))
                    conn.sendall(payload + b"\n")
                    result = bytearray()
                    while not result.endswith(b"\n"):
                        block = conn.recv(4096)
                        if not block: raise AssertionError("unexpected EOF")
                        result.extend(block)
                        assert len(result) <= 32769
                    return json.loads(result)
            proc.stdin.write(b"think [create(IpcRoom,10,r)]\nthink [create(IpcRoomTwo,10,r)]\n"); proc.stdin.flush()
            time.sleep(1)
            rid = str(uuid.uuid4())
            query = {"v": 1, "id": rid, "op": "topology.page", "cursor": 0, "limit": 8}
            response = request(json.dumps(query).encode())
            assert response["id"] == rid and response["status"] == "ok", response
            assert response["data"]["schema"] == 2 and response["data"]["coverage"] == "sealed"
            room = next(r["id"]["uuid"] for r in response["data"]["records"]
                        if r["id"]["kind"] == "room" and r["id"]["dbref"] != 0)
            query = {"v": 1, "id": str(uuid.uuid4()), "op": "room.revision", "room": room}
            revision = request(json.dumps(query).encode())
            assert revision["status"] == "ok" and revision["data"], revision
            query.update(op="room.region.set", revision="token", region=None)
            assert request(json.dumps(query).encode())["status"] == "forbidden"
            room_ids = [r["id"]["uuid"] for r in response["data"]["records"]
                        if r["id"]["kind"] == "room" and r["id"]["dbref"] != 0]
            assert len(room_ids) == 2
            bridge = {"v": 1, "id": str(uuid.uuid4()), "op": "prototype.bridge.create",
                      "first": room_ids[0], "second": room_ids[1]}
            assert request(json.dumps(bridge).encode())["status"] == "forbidden"
            assert request(b'{"v":1,"v":1}')["status"] == "invalid_request"
            client = subprocess.run(["python3", str(root / "tools/mull/mull-read.py"), str(path), "topology"], capture_output=True, text=True, timeout=20)
            assert client.returncode == 0, client.stderr
            assert json.loads(client.stdout)["data"]["schema"] == 2
            director = subprocess.run(["python3", str(root / "director/scout.py"), str(path), "--max-pages", "4"], capture_output=True, text=True, timeout=30)
            assert director.returncode == 0, director.stderr
            plan = json.loads(director.stdout)
            assert plan["status"] == "needs_review" and len(plan["attachments"]) == 2, plan
            assert len(plan["proposed_rooms"]) == 3 and len(plan["proposed_connections"]) == 4
            assert not plan["observation"]["atomic_snapshot"]
            sketch_path = work / "sketch.json"
            sketch_path.write_text(director.stdout)
            manifest_cmd = ["python3", str(root / "director/manifest.py")]
            generated = subprocess.run(manifest_cmd + ["from-sketch", str(sketch_path), "--theme", "Abandoned station"], capture_output=True, text=True, timeout=10)
            assert generated.returncode == 0, generated.stderr
            manifest = json.loads(generated.stdout)
            assert len(manifest["rooms"]) == 3 and len(manifest["exits"]) == 8
            assert {a["room_uuid"] for a in plan["attachments"]} == set(manifest["attachments"])
            manifest_path = work / "manifest.json"
            manifest_path.write_text(generated.stdout)
            checked = subprocess.run(manifest_cmd + ["validate", str(manifest_path)], capture_output=True, text=True, timeout=10)
            assert checked.returncode == 0, checked.stderr
            # The scout is read-only: only the two fixture rooms exist.
            check = request(json.dumps({"v": 1, "id": str(uuid.uuid4()), "op": "topology.page", "cursor": 0, "limit": 8}).encode())
            actual = [r for r in check["data"]["records"] if r["id"]["kind"] == "room" and r["id"]["dbref"] != 0]
            assert len(actual) == 2, actual
            proc.stdin.write(b"@shutdown\n"); proc.stdin.flush()
            assert proc.wait(timeout=30) == 0
            assert not path.exists()
            print("MULL IPC, Director and validated expansion manifest: passed")
        finally:
            if proc.poll() is None:
                proc.kill(); proc.wait()
