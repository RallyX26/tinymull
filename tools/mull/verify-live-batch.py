#!/usr/bin/env python3
"""Exercise fixed-content live batch creation in a disposable engine world."""
import json
import os
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
bin_dir = Path(os.environ.get("MULL_TEST_BIN", root / "mux/game/bin")).resolve()
with tempfile.TemporaryDirectory(prefix="mull-batch-") as directory:
    work = Path(directory)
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
mud_name BatchTest
command_quota_increment 10000
command_quota_max 10000
player_queue_limit 100000
include alias.conf
include compat.conf
''')
    def run(lines, enabled):
        env = os.environ.copy()
        env.pop("MULL_READ_SOCKET", None)
        env.pop("MULL_ENABLE_BATCH_PROTOTYPE", None)
        env["LD_LIBRARY_PATH"] = str(bin_dir)
        if enabled: env["MULL_ENABLE_BATCH_PROTOTYPE"] = "1"
        result = subprocess.run([str(bin_dir / "muxscript"), "-g", ".", "-c", "ids.conf"],
                                cwd=work, env=env, input="\n".join(lines + ["@shutdown"]) + "\n",
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90)
        assert result.returncode == 0, result.stdout
        return result.stdout.replace("\r", "")

    setup = run([
        "think [setq(0,create(BatchFirst,10,r))][attrib_set(#1/batch_first,%q0)]",
        "think [setq(0,create(BatchSecond,10,r))][attrib_set(#1/batch_second,%q0)]",
        "@pcreate BatchMortal=pass",
        "think BATCH_FIRST:[v(batch_first)]",
        "think BATCH_SECOND:[v(batch_second)]",
        "@mullbridge [mullid(v(batch_first))]=[mullid(v(batch_second))]",
    ], False)
    def value(text, label):
        found = re.search(r"^" + re.escape(label) + r":(.*)$", text, re.M)
        assert found, text
        return found.group(1)
    first, second = (int(value(setup, label).removeprefix("#")) for label in ("BATCH_FIRST", "BATCH_SECOND"))
    assert "MULL bridge created room" not in setup, setup
    db_path = next((work / "ids.d").glob("*.sqlite"))
    # Even with the opt-in enabled, an ordinary player cannot invoke it.
    mortal = run(["@force/now BatchMortal=@mullbridge [mullid(v(batch_first))]=[mullid(v(batch_second))]",
                  "think BATCH_MORTAL_FIRST:[mulltopology2(mid(v(batch_first),1,20),1)]"], True)
    assert "MULL bridge created room" not in mortal, mortal
    with sqlite3.connect(db_path) as db:
        original_top = db.execute("SELECT value FROM metadata WHERE key='db_top'").fetchone()[0]
        assert db.execute("SELECT exits FROM objects WHERE dbref=?", (first,)).fetchone()[0] == -1
        assert db.execute("SELECT exits FROM objects WHERE dbref=?", (second,)).fetchone()[0] == -1
        db.execute(f"CREATE TRIGGER fail_bridge AFTER UPDATE OF exits ON objects WHEN NEW.dbref={second} BEGIN SELECT RAISE(FAIL, 'test failure'); END")
    command = "@mullbridge [mullid(v(batch_first))]=[mullid(v(batch_second))]"
    failed = run([command, "think BATCH_FAIL_TOPO:[mulltopology2(0,8)]"], True)
    assert "MULL bridge refused or storage failed." in failed, failed
    assert json.loads(value(failed, "BATCH_FAIL_TOPO"))["db_top"] == original_top
    with sqlite3.connect(db_path) as db:
        assert db.execute("SELECT value FROM metadata WHERE key='db_top'").fetchone()[0] == original_top
        assert db.execute("SELECT count(*) FROM objects WHERE dbref>=?", (original_top,)).fetchone()[0] == 0
        assert db.execute("SELECT exits FROM objects WHERE dbref IN (?,?) ORDER BY dbref", (first, second)).fetchall() == [(-1,), (-1,)]
        db.execute("DROP TRIGGER fail_bridge")
        db.execute(f"CREATE TRIGGER ignore_bridge BEFORE UPDATE OF exits ON objects WHEN NEW.dbref={second} BEGIN SELECT RAISE(IGNORE); END")
    conflict = run([command, "think BATCH_CONFLICT_TOPO:[mulltopology2(0,8)]"], True)
    assert "MULL bridge refused or storage failed." in conflict, conflict
    assert json.loads(value(conflict, "BATCH_CONFLICT_TOPO"))["db_top"] == original_top
    with sqlite3.connect(db_path) as db:
        assert db.execute("SELECT value FROM metadata WHERE key='db_top'").fetchone()[0] == original_top
        assert db.execute("SELECT count(*) FROM objects WHERE dbref>=?", (original_top,)).fetchone()[0] == 0
        assert db.execute("SELECT exits FROM objects WHERE dbref IN (?,?) ORDER BY dbref", (first, second)).fetchall() == [(-1,), (-1,)]
        db.execute("DROP TRIGGER ignore_bridge")
    built = run([command, command,
                 "think BATCH_NEW_ID:[mullid(#" + str(original_top) + ")]",
                 "think BATCH_NEW_REF:[mullref(mullid(#" + str(original_top) + "))]",
                 "@tel me=[v(batch_first)]", "crossing", "think BATCH_MID:[loc(me)]",
                 "second return", "think BATCH_DEST:[loc(me)]"], True)
    assert built.count("MULL bridge created room #") == 1, built
    assert "MULL bridge refused or storage failed." in built, built
    assert value(built, "BATCH_NEW_REF") == "#" + str(original_top), built
    assert value(built, "BATCH_MID") == "#" + str(original_top), built
    assert value(built, "BATCH_DEST") == "#" + str(second), built
    room_id = value(built, "BATCH_NEW_ID")
    assert re.fullmatch(r"[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}", room_id)
    with sqlite3.connect(db_path) as db:
        assert db.execute("SELECT value FROM metadata WHERE key='db_top'").fetchone()[0] == original_top + 5
        assert db.execute("SELECT count(*) FROM objects WHERE dbref>=?", (original_top,)).fetchone()[0] == 5
    warm = run(["think BATCH_WARM_ID:[mullid(#" + str(original_top) + ")]",
                "think BATCH_WARM_REF:[mullref(" + room_id + ")]",
                "@tel me=[v(batch_first)]", "crossing", "second return",
                "think BATCH_WARM_DEST:[loc(me)]"], False)
    assert value(warm, "BATCH_WARM_ID") == room_id, warm
    assert value(warm, "BATCH_WARM_REF") == "#" + str(original_top), warm
    assert value(warm, "BATCH_WARM_DEST") == "#" + str(second), warm
    print("MULL live batch: opt-in, failure rollback, traversal and restart passed")
