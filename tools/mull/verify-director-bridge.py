#!/usr/bin/env python3
"""Exercise opt-in Director bridge creation against a disposable live engine."""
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
bin_dir = Path(os.environ.get("MULL_TEST_BIN", root / "mux/game/bin")).resolve()
with tempfile.TemporaryDirectory(prefix="mull-director-") as temp:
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
mud_name DirectorTest
command_quota_increment 10000
command_quota_max 10000
player_queue_limit 100000
include alias.conf
include compat.conf
''')
    path = work / "read.sock"
    env = os.environ.copy()
    env.update(MULL_READ_SOCKET=str(path), LD_LIBRARY_PATH=str(bin_dir),
               MULL_ENABLE_DIRECTOR_WRITES="1", MULL_ENABLE_BATCH_PROTOTYPE="1")
    with (work / "engine.log").open("w+") as log:
        proc = subprocess.Popen([str(bin_dir / "muxscript"), "-g", ".", "-c", "ids.conf"], cwd=work,
                                env=env, stdin=subprocess.PIPE, stdout=log, stderr=subprocess.STDOUT)
        try:
            until = time.monotonic() + 30
            while not path.exists():
                if proc.poll() is not None or time.monotonic() > until:
                    log.flush(); log.seek(0)
                    raise AssertionError("engine startup failed: " + log.read())
                time.sleep(.05)
            proc.stdin.write(b"think [setq(0,create(DirectorFirst,10,r))][attrib_set(#1/batch_first,%q0)]\n"
                             b"think [setq(0,create(DirectorSecond,10,r))][attrib_set(#1/batch_second,%q0)]\n")
            proc.stdin.flush()
            time.sleep(1)
            client = ["python3", str(root / "director/build_bridge.py"), str(path), "--max-pages", "4"]
            preview = subprocess.run(client, capture_output=True, text=True, timeout=30)
            assert preview.returncode == 0, preview.stderr
            plan = json.loads(preview.stdout)
            assert plan["status"] == "preview" and len(plan["attachments"]) == 2, plan
            committed = subprocess.run(client + ["--commit"], capture_output=True, text=True, timeout=30)
            assert committed.returncode == 0, committed.stderr
            result = json.loads(committed.stdout)
            assert result["status"] == "committed" and result["attachments"] == plan["attachments"], result
            uid = uuid.UUID(result["room_uuid"])
            assert uid.version == 4 and str(uid) == result["room_uuid"]
            # Replaying the exact typed request must not produce a second bridge:
            # current attachment exit heads are revalidated by the engine.
            payload = {"v": 1, "id": str(uuid.uuid4()), "op": "prototype.bridge.create",
                       "first": plan["attachments"][0], "second": plan["attachments"][1]}
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
                conn.settimeout(20); conn.connect(str(path))
                conn.sendall(json.dumps(payload).encode() + b"\n")
                data = bytearray()
                while not data.endswith(b"\n"):
                    block = conn.recv(4096)
                    if not block: raise AssertionError("incomplete replay response")
                    data.extend(block)
                    assert len(data) <= 32769
                assert json.loads(data)["status"] == "assignment_forbidden"
            proc.stdin.write(("think BATCH_DIRECTOR_ROOM:[mullref(" + result["room_uuid"] + ")]\n"
                              "@tel me=[v(batch_first)]\ncrossing\n"
                              "think BATCH_DIRECTOR_MID:[loc(me)]\n"
                              "second return\nthink BATCH_DIRECTOR_DEST:[loc(me)]\n@shutdown\n").encode())
            proc.stdin.flush()
            assert proc.wait(timeout=30) == 0
            log.flush(); log.seek(0); output = log.read().replace("\r", "")
            lines = dict(line.split(":", 1) for line in output.splitlines() if line.startswith("BATCH_DIRECTOR_"))
            assert lines["BATCH_DIRECTOR_ROOM"] == lines["BATCH_DIRECTOR_MID"], output
            # Which room is 'second' depends on the scout's stable ranking;
            # test that normal traversal resolves a live room.
            assert lines["BATCH_DIRECTOR_DEST"].startswith("#") and lines["BATCH_DIRECTOR_DEST"] != "#-1", output
        finally:
            if proc.poll() is None: proc.kill(); proc.wait()
    # A normal warm start without either write flag must preserve the room.
    warm_env = os.environ.copy(); warm_env["LD_LIBRARY_PATH"] = str(bin_dir)
    for name in ("MULL_READ_SOCKET", "MULL_ENABLE_DIRECTOR_WRITES", "MULL_ENABLE_BATCH_PROTOTYPE"):
        warm_env.pop(name, None)
    commands = ("think BATCH_WARM:[mullref(" + result["room_uuid"] + ")]\n@shutdown\n").encode()
    warm = subprocess.run([str(bin_dir / "muxscript"), "-g", ".", "-c", "ids.conf"], cwd=work,
                          env=warm_env, input=commands, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
    assert warm.returncode == 0 and b"BATCH_WARM:#" in warm.stdout and b"BATCH_WARM:#-1" not in warm.stdout, warm.stdout
    print("MULL Director opt-in bridge: preview, creation, replay guard, traversal and restart passed")
