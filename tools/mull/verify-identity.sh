#!/usr/bin/env bash
# Real engine MULL identity lifecycle and persistence gate.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
BIN="$ROOT/mux/game/bin"
WORK=$(mktemp -d)
cleanup() {
    local rc=$?
    if [[ $rc -ne 0 ]]; then
        for log in "$WORK"/*.log; do
            [[ -f "$log" ]] || continue
            echo "=== $(basename "$log") ===" >&2
            cat "$log" >&2
        done
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

cd "$WORK"
mkdir ids.d logs text
ln -s "$BIN" bin
cp "$ROOT/mux/game/alias.conf" "$ROOT/mux/game/compat.conf" .
cat > ids.conf <<'CONF'
input_database ids.d/ids.db
output_database ids.d/ids.db.new
crash_database ids.d/ids.db.CRASH
mail_database ids.d/mail.db
comsys_database ids.d/comsys.db
port 2860
mud_name IdentityTest
command_quota_increment 10000
command_quota_max 10000
player_queue_limit 100000
include alias.conf
include compat.conf
CONF

export LD_LIBRARY_PATH="$BIN"
run() {
    timeout 90 "$BIN/muxscript" -g . -c ids.conf "$@"
}

cat > setup.in <<'MUX'
@mullidentity status
@mullidentity migrate=0
@pcreate IdentityOwner=pass
think [setq(0,create(IdentityRoom,10,r))][attrib_set(#1/id_room,%q0)]
think [setq(0,create(IdentityThing,10))][attrib_set(#1/id_thing,%q0)]
think [setq(0,create(IdentityRegion,10))][attrib_set(#1/id_region,%q0)]
@set [v(id_region)]=REGION
@chzone [v(id_room)]=[v(id_region)]
@open IdentityExit=[v(id_room)]
think [setq(0,num(IdentityExit))][attrib_set(#1/id_exit,%q0)]
@open IdentityUnlinked
think [setq(0,num(IdentityUnlinked))][attrib_set(#1/id_unlinked,%q0)]
@open IdentityHome=home
think [setq(0,num(IdentityHome))][attrib_set(#1/id_home,%q0)]
think [setq(0,clone(v(id_thing),IdentityClone))][attrib_set(#1/id_clone,%q0)]
think MULL_ID_LIMBO:[mullid(#0)]
think MULL_ID_WIZARD:[mullid(#1)]
think MULL_ID_PLAYER:[mullid(num(*IdentityOwner))]
think MULL_ID_ROOM:[mullid(v(id_room))]
think MULL_ID_THING:[mullid(v(id_thing))]
think MULL_ID_EXIT:[mullid(v(id_exit))]
think MULL_ID_CLONE:[mullid(v(id_clone))]
think MULL_ID_REGION:[mullid(v(id_region))]
think MULL_ID_REF_ROOM:[mullref(mullid(v(id_room)))]
think MULL_ID_ROOM_REF:[v(id_room)]
think MULL_ID_REF_PLAYER:[mullref(mullid(num(*IdentityOwner)))]
think MULL_ID_PLAYER_REF:[num(*IdentityOwner)]
think MULL_ID_REF_INVALID:[mullref(bogus)]
think MULL_ID_REF_UNKNOWN:[mullref(00000000-0000-4000-8000-000000000000)]
think [attrib_set(#1/id_initial_revision,mullroomrevision(mullid(v(id_room))))]
think MULL_REV_INITIAL:[v(id_initial_revision)]
think MULL_REV_CHECK:[mullroomzonecheck(mullid(v(id_room)),v(id_initial_revision),none)]
think MULL_REV_CHECK_REGION:[mullroomzonecheck(mullid(v(id_room)),v(id_initial_revision),mullid(v(id_region)))]
think MULL_REV_BAD_DEST:[mullroomzonecheck(mullid(v(id_room)),v(id_initial_revision),mullid(v(id_thing)))]
think MULL_REV_UNKNOWN_DEST:[mullroomzonecheck(mullid(v(id_room)),v(id_initial_revision),00000000-0000-4000-8000-000000000000)]
think MULL_REV_ROOT:[mullroomrevision(mullid(#0))]
think MULL_REV_AFTER_CHECK:[mullroomrevision(mullid(v(id_room)))]
@chzone [v(id_room)]=[v(id_region)]
think MULL_REV_NOOP:[mullroomrevision(mullid(v(id_room)))]
think [setq(0,create(IdentityOtherRoom,10,r))][attrib_set(#1/id_other_room,%q0)]
@chzone [v(id_other_room)]=[v(id_region)]
think MULL_REV_UNRELATED:[mullroomrevision(mullid(v(id_room)))]
@chzone [v(id_room)]=none
think MULL_REV_DETACHED:[mullroomrevision(mullid(v(id_room)))]
think MULL_REV_STALE:[mullroomzonecheck(mullid(v(id_room)),v(id_initial_revision),mullid(v(id_region)))]
@chzone [v(id_room)]=[v(id_region)]
think MULL_REV_ABA:[mullroomzonecheck(mullid(v(id_room)),v(id_initial_revision),none)]
think [attrib_set(#1/id_final_revision,mullroomrevision(mullid(v(id_room))))]
think MULL_REV_FINAL:[v(id_final_revision)]
think MULL_REV_CURRENT:[mullroomzonecheck(mullid(v(id_room)),v(id_final_revision),none)]
@chzone [v(id_other_room)]=none
think [setq(0,create(IdentityLegacyRoom,10,r))][attrib_set(#1/id_legacy_room,%q0)]
@chzone [v(id_legacy_room)]=[v(id_other_room)]
think MULL_REV_LEGACY_ROOM:[mullroomrevision(mullid(v(id_legacy_room)))]
think MULL_REV_LEGACY_MASTER:[mullroomzonecheck(mullid(v(id_other_room)),mullroomrevision(mullid(v(id_other_room))),mullid(v(id_region)))]
think MULL_TOPO_ROOM:[mulltopology2(mid(v(id_room),1,20),1)]
think MULL_TOPO_REGION:[mulltopology2(mid(v(id_region),1,20),1)]
think MULL_TOPO_LINKED:[mulltopology2(mid(v(id_exit),1,20),1)]
think MULL_TOPO_UNLINKED:[mulltopology2(mid(v(id_unlinked),1,20),1)]
think MULL_TOPO_HOME:[mulltopology2(mid(v(id_home),1,20),1)]
think MULL_TOPO_V1:[mulltopology(mid(v(id_room),1,20),1)]
think MULL_TOPO_SKIP:[mulltopology2(mid(v(id_thing),1,20),1)]
think MULL_TOPO_PAGE:[mulltopology2(0,8)]
think MULL_TOPO_TAIL:[mulltopology2(json_query(mulltopology2(0,1),get,$.db_top),1)]
think MULL_TOPO_INVALID:[mulltopology2(0,9)]
@name [v(id_thing)]=RenamedIdentityThing
@chown [v(id_thing)]=IdentityOwner
@wipe [v(id_thing)]/*
&*MULLIDENTITY [v(id_thing)]=forged
think MULL_ID_EDITED:[mullid(v(id_thing))]
think MULL_ID_BAD:[mullid(IdentityRoom)]
think [setq(0,create(IdentityDoomed,10))][attrib_set(#1/id_doomed,%q0)]
think [attrib_set(#1/id_doomed_uuid,mullid(v(id_doomed)))]
think MULL_ID_DOOMED:[v(id_doomed_uuid)]
think MULL_ID_DOOMED_REF:[v(id_doomed)]
@destroy/instant [v(id_doomed)]
think MULL_ID_DESTROYED:[mullid(v(id_doomed))]
think MULL_ID_REF_DESTROYED:[mullref(v(id_doomed_uuid))]
@shutdown
MUX
run < setup.in > setup.log 2>&1
tr -d '\r' < setup.log > setup.normalized
grep -Fxq 'MULL identity coverage: sealed.' setup.normalized
grep -Fxq 'MULL identity coverage already sealed; migration refused.' setup.normalized
uuid='[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
id() {
    sed -n "s/^MULL_ID_$1://p" "$2"
}
for key in LIMBO WIZARD PLAYER ROOM THING EXIT CLONE DOOMED; do
    [[ $(id "$key" setup.normalized) =~ ^$uuid$ ]]
done
[[ $(for key in LIMBO WIZARD PLAYER ROOM THING EXIT CLONE DOOMED; do id "$key" setup.normalized; done | sort -u | wc -l) -eq 8 ]]
[[ $(id THING setup.normalized) == "$(id EDITED setup.normalized)" ]]
grep -Fxq 'MULL_ID_BAD:#-1 INVALID MULL OBJECT' setup.normalized
grep -Fxq 'MULL_ID_DESTROYED:#-1 INVALID MULL OBJECT' setup.normalized
echo "MULL native identity create, clone, edits and destruction: passed"
rev() {
    sed -n "s/^MULL_REV_$1://p" "$2"
}
initial=$(rev INITIAL setup.normalized)
final=$(rev FINAL setup.normalized)
detached=$(rev DETACHED setup.normalized)
[[ "$initial" =~ ^$uuid/$uuid/[0-9]+/$uuid$ ]]
[[ "$final" =~ ^$uuid/$uuid/[0-9]+/$uuid$ ]]
[[ "$detached" =~ ^$uuid/$uuid/[0-9]+/none$ ]]
[[ "$initial" != "$final" && "$detached" != "$initial" && "$detached" != "$final" ]]
for key in AFTER_CHECK NOOP UNRELATED; do
    [[ $(rev "$key" setup.normalized) == "$initial" ]]
done
for key in CHECK CHECK_REGION CURRENT; do
    grep -Fxq "MULL_REV_$key:1" setup.normalized
done
for key in BAD_DEST UNKNOWN_DEST; do
    grep -Fxq "MULL_REV_$key:#-1 INVALID MULL REGION" setup.normalized
done
for key in STALE ABA; do
    grep -Fxq "MULL_REV_$key:#-1 STALE MULL REVISION" setup.normalized
done
for key in ROOT LEGACY_ROOM; do
    grep -Fxq "MULL_REV_$key:#-1 INVALID MULL ROOM" setup.normalized
done
grep -Fxq 'MULL_REV_LEGACY_MASTER:#-1 MULL REGION ASSIGNMENT FORBIDDEN' setup.normalized
echo "MULL room revisions and read-only typed preflight, native edits and ABA: passed"
[[ $(id REF_ROOM setup.normalized) == "$(id ROOM_REF setup.normalized)" ]]
[[ $(id REF_PLAYER setup.normalized) == "$(id PLAYER_REF setup.normalized)" ]]
grep -Fxq 'MULL_ID_REF_INVALID:#-1 INVALID MULL ID' setup.normalized
grep -Fxq 'MULL_ID_REF_UNKNOWN:#-1 MULL ID NOT FOUND' setup.normalized
grep -Fxq 'MULL_ID_REF_DESTROYED:#-1 MULL ID NOT FOUND' setup.normalized
grep -Fxq 'MULL_TOPO_INVALID:#-1 INVALID TOPOLOGY PAGE' setup.normalized
python3 - <<'PY'
import json, pathlib, re
lines = dict(line.split(":", 1) for line in pathlib.Path("setup.normalized").read_text().splitlines()
             if line.startswith(("MULL_ID_", "MULL_TOPO_")))
def page(key):
    p = json.loads(lines["MULL_TOPO_" + key])
    assert p["schema"] == 2 and p["coverage"] == "sealed", p
    return p
def record(key):
    p = page(key)
    assert len(p["records"]) == 1, p
    rec = p["records"][0]
    assert p["cursor"] == rec["id"]["dbref"], p
    for ref in rec.values():
        if ref is None:
            continue
        if ref["state"] == "live":
            assert re.fullmatch(r"[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}", ref["uuid"]), ref
        else:
            assert ref["uuid"] is None, ref
    return rec
room, region, linked = map(record, ("ROOM", "REGION", "LINKED"))
assert room["id"]["uuid"] == lines["MULL_ID_ROOM"]
assert room["id"]["kind"] == "room" and not room["id"]["region"]
assert region["id"]["uuid"] == lines["MULL_ID_REGION"] and region["id"]["region"]
assert region["id"]["kind"] == "thing"
assert room["zone"] == region["id"] and room["zone_parent"]["state"] == "none"
assert linked["id"]["uuid"] == lines["MULL_ID_EXIT"]
assert linked["source"]["uuid"] == lines["MULL_ID_LIMBO"]
assert linked["destination"] == room["id"]
assert record("UNLINKED")["destination"] == {"dbref": -1, "state": "unlinked", "uuid": None}
assert record("HOME")["destination"] == {"dbref": -3, "state": "home", "uuid": None}
v1 = json.loads(lines["MULL_TOPO_V1"])
assert v1["schema"] == 1 and "coverage" not in v1
assert "uuid" not in v1["records"][0]["id"]
p = page("SKIP")
assert p["records"] == [] and p["next"] == p["cursor"] + 1
p = page("PAGE")
assert p["next"] == min(8, p["db_top"]) and len(p["records"]) <= 8
p = page("TAIL")
assert p["records"] == [] and p["next"] is None and p["cursor"] == p["db_top"]
print("MULL identity-aware topology, UUID reverse lookup and bounds: passed")
PY

dbs=(ids.d/*.sqlite)
[[ ${#dbs[@]} -eq 1 && -f "${dbs[0]}" ]]
db="${dbs[0]}"
cat > warm.in <<'MUX'
think MULL_ID_ROOM:[mullid(v(id_room))]
think MULL_ID_THING:[mullid(v(id_thing))]
think MULL_ID_EXIT:[mullid(v(id_exit))]
think MULL_ID_CLONE:[mullid(v(id_clone))]
think [setq(0,create(IdentityReplacement,10))][attrib_set(#1/id_replacement,%q0)]
think MULL_ID_REUSED_REF:[v(id_replacement)]
think MULL_ID_REUSED:[mullid(v(id_replacement))]
think MULL_ID_REF_REUSED:[mullref(mullid(v(id_replacement)))]
think MULL_ID_REF_RETIRED:[mullref(v(id_doomed_uuid))]
think MULL_REV_WARM:[mullroomrevision(mullid(v(id_room)))]
think MULL_REV_OLD_EPOCH:[mullroomzonecheck(mullid(v(id_room)),v(id_final_revision),none)]
think MULL_REV_WARM_CHECK:[mullroomzonecheck(mullid(v(id_room)),mullroomrevision(mullid(v(id_room))),none)]
think MULL_ID_REF_ROOM:[mullref(mullid(v(id_room)))]
think MULL_TOPO_ROOM:[mulltopology2(mid(v(id_room),1,20),1)]
think MULL_TOPO_REGION:[mulltopology2(mid(v(id_region),1,20),1)]
think MULL_TOPO_LINKED:[mulltopology2(mid(v(id_exit),1,20),1)]
MUX
# Force a migration fixture whose high slots cannot fit in the first page.
for i in $(seq 1 34); do
    printf 'think [create(IdentityMigrationRoom%02d,10,r)]\n' "$i" >> warm.in
done
printf '%s\n' '@shutdown' >> warm.in
run < warm.in > warm.log 2>&1
grep -Fq 'Warm-started from SQLite database' warm.log
tr -d '\r' < warm.log > warm.normalized
for key in ROOM THING EXIT CLONE; do
    [[ $(id "$key" warm.normalized) == "$(id "$key" setup.normalized)" ]]
done
[[ $(id REUSED_REF warm.normalized) == "$(id DOOMED_REF setup.normalized)" ]]
[[ $(id REUSED warm.normalized) =~ ^$uuid$ ]]
[[ $(id REUSED warm.normalized) != "$(id DOOMED setup.normalized)" ]]
echo "MULL native identity warm reload and recycled dbref: passed"
warm=$(rev WARM warm.normalized)
[[ "$warm" =~ ^$uuid/$uuid/[0-9]+/$uuid$ ]]
[[ "${warm%%/*}" != "${final%%/*}" ]]
grep -Fxq 'MULL_REV_OLD_EPOCH:#-1 STALE MULL REVISION' warm.normalized
grep -Fxq 'MULL_REV_WARM_CHECK:1' warm.normalized
echo "MULL restart rotates revision epoch and invalidates prior proposals: passed"
[[ $(id REF_ROOM warm.normalized) == "$(id ROOM_REF setup.normalized)" ]]
[[ $(id REF_REUSED warm.normalized) == "$(id REUSED_REF warm.normalized)" ]]
grep -Fxq 'MULL_ID_REF_RETIRED:#-1 MULL ID NOT FOUND' warm.normalized
python3 - <<'PY'
import json, pathlib
def records(path):
    return {key: json.loads(value)["records"]
            for key, value in (line.split(":", 1) for line in pathlib.Path(path).read_text().splitlines()
                               if line.startswith(("MULL_TOPO_ROOM:", "MULL_TOPO_REGION:", "MULL_TOPO_LINKED:")))}
assert records("setup.normalized") == records("warm.normalized")
assert len(records("warm.normalized")) == 3
print("MULL identity-aware topology and reverse index survive warm restart: passed")
PY

# Typed native mutation: current token, malformed/stale/forbidden inputs,
# route-cache change across REGIONs, and persisted result.
cat > commit.in <<'MUX'
think [setq(0,create(IdentityRegionB,10))][attrib_set(#1/id_region_b,%q0)]
@set [v(id_region_b)]=REGION
think [setq(0,create(IdentityRouteSource,10,r))][attrib_set(#1/id_route_source,%q0)]
@chzone [v(id_route_source)]=[v(id_region)]
@set [v(id_route_source)]=NAVIGABLE
@set [v(id_room)]=NAVIGABLE
@tel me=[v(id_route_source)]
@open IdentityRoute=[v(id_room)]
think [attrib_set(#1/id_route_exit,lastcreate(me,e))]
@tel me=#0
think MULL_COMMIT_REGION_REF:[v(id_region_b)]
think MULL_COMMIT_REGION_UUID:[mullid(v(id_region_b))]
think MULL_COMMIT_EXIT:[v(id_route_exit)]
think MULL_COMMIT_ROUTE_BEFORE:[route(v(id_route_source),v(id_room))]
think [attrib_set(#1/id_commit_initial,mullroomrevision(mullid(v(id_room))))]
think MULL_COMMIT_INITIAL:[v(id_commit_initial)]
&mull_room_uuid IdentityOwner=[mullid(v(id_room))]
&mull_rev IdentityOwner=[v(id_commit_initial)]
@force/now IdentityOwner=@mullroomzone [get(*IdentityOwner/mull_room_uuid)]=[get(*IdentityOwner/mull_rev)],none
think MULL_COMMIT_MORTAL:[mullroomrevision(mullid(v(id_room)))]
@mullroomzone [mullid(v(id_room))]=[v(id_commit_initial)]
@mullroomzone [mullid(v(id_room))]=[v(id_final_revision)],none
@mullroomzone [mullid(v(id_room))]=[v(id_commit_initial)],[mullid(v(id_thing))]
@set [v(id_room)]=INHERIT
think MULL_COMMIT_UNSAFE_CHECK:[mullroomzonecheck(mullid(v(id_room)),v(id_commit_initial),none)]
@mullroomzone [mullid(v(id_room))]=[v(id_commit_initial)],none
@set [v(id_room)]=!INHERIT
think MULL_COMMIT_REJECTED:[mullroomrevision(mullid(v(id_room)))]
@mullroomzone [mullid(v(id_room))]=[v(id_commit_initial)],[mullid(v(id_region))]
think MULL_COMMIT_NOOP:[mullroomrevision(mullid(v(id_room)))]
@mullroomzone [mullid(v(id_room))]=[v(id_commit_initial)],[mullid(v(id_region_b))]
think MULL_COMMIT_MOVED:[mullroomrevision(mullid(v(id_room)))]
think MULL_COMMIT_ROUTE_AFTER:[route(v(id_route_source),v(id_room))]
@mullroomzone [mullid(v(id_room))]=[v(id_commit_initial)],none
think MULL_COMMIT_AFTER_STALE:[mullroomrevision(mullid(v(id_room)))]
@shutdown
MUX
run < commit.in > commit.log 2>&1
tr -d '\r' < commit.log > commit.normalized
commit_value() {
    sed -n "s/^MULL_COMMIT_$1://p" "$2"
}
commit_initial=$(commit_value INITIAL commit.normalized)
commit_moved=$(commit_value MOVED commit.normalized)
region_b=$(commit_value REGION_UUID commit.normalized)
[[ "$commit_initial" =~ ^$uuid/$uuid/[0-9]+/$uuid$ ]]
[[ "$commit_moved" =~ ^$uuid/$uuid/[0-9]+/$uuid$ ]]
[[ "$region_b" =~ ^$uuid$ && "$commit_moved" == */"$region_b" ]]
[[ "$commit_moved" != "$commit_initial" ]]
for key in MORTAL REJECTED NOOP; do
    [[ $(commit_value "$key" commit.normalized) == "$commit_initial" ]]
done
[[ $(commit_value AFTER_STALE commit.normalized) == "$commit_moved" ]]
[[ $(commit_value EXIT commit.normalized) =~ ^#[0-9]+$ ]]
[[ $(commit_value ROUTE_BEFORE commit.normalized) == "$(commit_value EXIT commit.normalized)" ]]
[[ $(commit_value ROUTE_AFTER commit.normalized) == "$(commit_value EXIT commit.normalized)" ]]
grep -Fxq 'Usage: @mullroomzone <room-uuid>=<revision>,<region-uuid|none>' commit.normalized
grep -Fxq '#-1 INVALID MULL REGION' commit.normalized
grep -Fxq 'MULL_COMMIT_UNSAFE_CHECK:#-1 MULL ROOM HAS FLAGS OR POWERS TO STRIP' commit.normalized
grep -Fxq '#-1 MULL ROOM HAS FLAGS OR POWERS TO STRIP' commit.normalized
[[ $(grep -Fxc '#-1 STALE MULL REVISION' commit.normalized) -eq 2 ]]
[[ $(grep -Fxc 'MULL room membership committed.' commit.normalized) -eq 2 ]]
room_ref=$(id ROOM_REF setup.normalized)
region_ref=$(commit_value REGION_REF commit.normalized)
[[ "$room_ref" =~ ^#[0-9]+$ && "$region_ref" =~ ^#[0-9]+$ ]]
room_slot=${room_ref:1}
region_slot=${region_ref:1}
[[ $(sqlite3 "$db" "SELECT zone FROM objects WHERE dbref=$room_slot;") == "$region_slot" ]]
echo "MULL typed zone commit validates proposals, updates routes and persists: passed"

# Inject failures only in this disposable database, never in production.
# AFTER / FAIL deliberately leaves an update in the transaction until the
# caller rolls it back; BEFORE / IGNORE exercises zero-row conflict handling.
cat > fault.in <<'MUX'
think MULL_COMMIT_BEFORE:[mullroomrevision(mullid(v(id_room)))]
think MULL_COMMIT_FAULT_ROUTE_BEFORE:[route(v(id_route_source),v(id_room))]
@mullroomzone [mullid(v(id_room))]=[mullroomrevision(mullid(v(id_room)))],none
think MULL_COMMIT_AFTER:[mullroomrevision(mullid(v(id_room)))]
think MULL_COMMIT_FAULT_ROUTE:[route(v(id_route_source),v(id_room))]
@shutdown
MUX
for fault in error conflict; do
    if [[ "$fault" == error ]]; then
        sqlite3 "$db" "CREATE TRIGGER mull_test_fault AFTER UPDATE OF zone ON objects
            WHEN OLD.dbref=$room_slot AND OLD.zone=$region_slot AND NEW.zone=-1
            BEGIN SELECT RAISE(FAIL, 'MULL test storage failure'); END;"
        expected='#-1 MULL STORAGE ERROR'
    else
        sqlite3 "$db" "CREATE TRIGGER mull_test_fault BEFORE UPDATE OF zone ON objects
            WHEN OLD.dbref=$room_slot AND OLD.zone=$region_slot AND NEW.zone=-1
            BEGIN SELECT RAISE(IGNORE); END;"
        expected='#-1 MULL STORAGE CONFLICT'
    fi
    run < fault.in > "$fault.log" 2>&1
    tr -d '\r' < "$fault.log" > "$fault.normalized"
    grep -Fq 'Warm-started from SQLite database' "$fault.log"
    grep -Fxq "$expected" "$fault.normalized"
    before=$(commit_value BEFORE "$fault.normalized")
    [[ "$before" =~ ^$uuid/$uuid/[0-9]+/$uuid$ && "$before" == */"$region_b" ]]
    [[ $(commit_value AFTER "$fault.normalized") == "$before" ]]
    [[ $(commit_value FAULT_ROUTE_BEFORE "$fault.normalized") == "$(commit_value EXIT commit.normalized)" ]]
    [[ $(commit_value FAULT_ROUTE "$fault.normalized") == "$(commit_value FAULT_ROUTE_BEFORE "$fault.normalized")" ]]
    [[ $(sqlite3 "$db" "SELECT zone FROM objects WHERE dbref=$room_slot;") == "$region_slot" ]]
    sqlite3 "$db" 'DROP TRIGGER mull_test_fault;'
done
echo "MULL SQLite write failure and zero-row conflict leave world and revision unchanged: passed"

# Re-run the exact proposal path with no fault injection. Verify durable
# detach, then warm-start again to check the persisted membership.
run < fault.in > recovered.log 2>&1
tr -d '\r' < recovered.log > recovered.normalized
grep -Fxq 'MULL room membership committed.' recovered.normalized
before=$(commit_value BEFORE recovered.normalized)
after=$(commit_value AFTER recovered.normalized)
[[ "$before" == */"$region_b" && "$after" =~ ^$uuid/$uuid/[0-9]+/none$ ]]
[[ "$before" != "$after" ]]
[[ $(sqlite3 "$db" "SELECT zone FROM objects WHERE dbref=$room_slot;") == "-1" ]]
printf '%s\n' 'think MULL_COMMIT_RESTART:[mullroomrevision(mullid(v(id_room)))]' '@shutdown' > commit-warm.in
run --readonly < commit-warm.in > commit-warm.log 2>&1
tr -d '\r' < commit-warm.log > commit-warm.normalized
grep -Fq 'Warm-started from SQLite database' commit-warm.log
[[ $(commit_value RESTART commit-warm.normalized) =~ ^$uuid/$uuid/[0-9]+/none$ ]]
echo "MULL typed detach recovers after storage failures and survives restart: passed"

# Native dbconvert must preserve UUIDs without treating them as softcode.
query='SELECT object,attrnum,CAST(value AS TEXT) FROM attributes WHERE attrnum IN (235,236) ORDER BY object,attrnum;'
sqlite3 "$db" "$query" > original.ids
[[ -s original.ids ]]
timeout 90 "$BIN/dbconvert" -d "${db%.sqlite}" -u -o "$WORK/world.flat" > export.log 2>&1
timeout 90 "$BIN/dbconvert" -d "$WORK/ids.d/copy" -l -i "$WORK/world.flat" > import.log 2>&1
sqlite3 "$WORK/ids.d/copy.sqlite" "$query" > copy.ids
diff -u original.ids copy.ids
[[ $(sqlite3 "$WORK/ids.d/copy.sqlite" 'SELECT count(*) FROM attributes WHERE object=0 AND attrnum=236;') == 1 ]]
echo "MULL native identity flatfile export/import: passed"

# A new world is automatically sealed; removing an ID while retaining the
# marker must fail closed. Don't regenerate the ID after an offline loss.
sqlite3 "$db" 'DELETE FROM attributes WHERE object=0 AND attrnum=235;'
rc=0
run --readonly < /dev/null > sealed-missing.log 2>&1 || rc=$?
[[ $rc -eq 2 ]]
grep -Fq 'Invalid MULL identity at object #0' sealed-missing.log
[[ $(sqlite3 "$db" 'SELECT count(*) FROM attributes WHERE object=0 AND attrnum=235;') == 0 ]]
echo "MULL sealed identity loss rejected without regeneration: passed"

# Simulate a pre-coverage legacy world using the disposable fixture. Remove
# the marker and a second ID beyond the first 32-slot page.
high=$(sqlite3 "$db" 'SELECT max(object) FROM attributes WHERE attrnum=235;')
[[ "$high" -ge 32 && "$high" -lt 64 ]]
sqlite3 "$db" "DELETE FROM attributes WHERE (object=0 AND attrnum=236) OR (object=$high AND attrnum=235);"
printf '%s\n' '@mullidentity status' 'think MULL_ID_LEGACY:[mullid(#0)]' 'think MULL_ID_LEGACY_READ:[mullref(mullid(#1))]' 'think MULL_TOPO_LEGACY:[mulltopology2(0,1)]' 'think MULL_REV_UNSEALED:[mullroomrevision(mullid(v(id_room)))]' 'think MULL_REV_UNSEALED_CHECK:[mullroomzonecheck(mullid(v(id_room)),v(id_final_revision),none)]' '@mullroomzone [mullid(v(id_room))]=[v(id_final_revision)],none' '@shutdown' > legacy.in
run --readonly < legacy.in > legacy.log 2>&1
tr -d '\r' < legacy.log > legacy.normalized
grep -Fxq 'MULL identity coverage: unsealed.' legacy.normalized
grep -Fxq 'MULL_ID_LEGACY:#-1 MULL ID UNASSIGNED' legacy.normalized
grep -Fxq 'MULL_ID_LEGACY_READ:#-1 MULL IDENTITY NOT SEALED' legacy.normalized
grep -Fxq 'MULL_TOPO_LEGACY:#-1 MULL IDENTITY NOT SEALED' legacy.normalized
grep -Fxq 'MULL_REV_UNSEALED:#-1 MULL IDENTITY NOT SEALED' legacy.normalized
grep -Fxq 'MULL_REV_UNSEALED_CHECK:#-1 MULL IDENTITY NOT SEALED' legacy.normalized
grep -Fxq '#-1 MULL IDENTITY NOT SEALED' legacy.normalized
[[ $(sqlite3 "$db" 'SELECT count(*) FROM attributes WHERE object=0 AND attrnum=235;') == 0 ]]
echo "MULL native identity legacy missing ID remains unassigned: passed"

cat > first-page.in <<'MUX'
@mullidentity migrate=-1
@mullidentity migrate=0
think MULL_ID_MIGRATED_ROOT:[mullid(#0)]
@mullidentity seal
@shutdown
MUX
run < first-page.in > first-page.log 2>&1
tr -d '\r' < first-page.log > first-page.normalized
grep -Fxq 'Usage: @mullidentity status|migrate=<cursor>|seal' first-page.normalized
grep -Fxq 'MULL identity migration: scanned 32, assigned 1.' first-page.normalized
grep -Fxq 'Next page: @mullidentity migrate=32' first-page.normalized
grep -Fxq "MULL identity seal refused at #$high." first-page.normalized
[[ $(id MIGRATED_ROOT first-page.normalized) =~ ^$uuid$ ]]
[[ $(sqlite3 "$db" 'SELECT count(*) FROM attributes WHERE attrnum=236;') == 0 ]]
cat > second-page.in <<'MUX'
@mullidentity status
@mullidentity migrate=0
@mullidentity migrate=32
think MULL_ID_MIGRATED_ROOT:[mullid(#0)]
think MULL_ID_ROOM:[mullid(v(id_room))]
@mullidentity seal
think MULL_ID_REF_MIGRATED:[mullref(mullid(#0))]
think MULL_TOPO_MIGRATED:[mulltopology2(0,1)]
@mullidentity migrate=0
@shutdown
MUX
run < second-page.in > second-page.log 2>&1
tr -d '\r' < second-page.log > second-page.normalized
grep -Fq 'Warm-started from SQLite database' second-page.log
grep -Fxq 'MULL identity coverage: unsealed.' second-page.normalized
grep -Fxq 'MULL identity migration: scanned 32, assigned 0.' second-page.normalized
grep -Eq '^MULL identity migration: scanned [0-9]+, assigned 1\.$' second-page.normalized
grep -Fxq 'MULL identity coverage: sealed.' second-page.normalized
grep -Fxq 'MULL identity coverage already sealed; migration refused.' second-page.normalized
[[ $(id MIGRATED_ROOT second-page.normalized) == "$(id MIGRATED_ROOT first-page.normalized)" ]]
[[ $(id ROOM second-page.normalized) == "$(id ROOM setup.normalized)" ]]
[[ $(sqlite3 "$db" "SELECT count(*) FROM attributes WHERE attrnum=235 AND object IN (0,$high);") == 2 ]]
[[ $(sqlite3 "$db" 'SELECT count(*) FROM attributes WHERE object=0 AND attrnum=236;') == 1 ]]
echo "MULL bounded legacy migration, restart/resume, and explicit seal: passed"
grep -Fxq 'MULL_ID_REF_MIGRATED:#0' second-page.normalized
python3 - <<'PY'
import json, pathlib
lines = dict(line.split(":", 1) for line in pathlib.Path("second-page.normalized").read_text().splitlines()
             if line.startswith(("MULL_ID_", "MULL_TOPO_")))
p = json.loads(lines["MULL_TOPO_MIGRATED"])
assert p["schema"] == 2 and p["coverage"] == "sealed"
assert p["records"][0]["id"]["uuid"] == lines["MULL_ID_MIGRATED_ROOT"]
print("MULL identity-aware queries enabled only after coverage seal: passed")
PY

# Verify the persisted marker rather than only the in-process command output.
printf '%s\n' '@mullidentity status' 'think MULL_ID_MIGRATED_ROOT:[mullid(#0)]' '@shutdown' > sealed-warm.in
run --readonly < sealed-warm.in > sealed-warm.log 2>&1
tr -d '\r' < sealed-warm.log > sealed-warm.normalized
grep -Fxq 'MULL identity coverage: sealed.' sealed-warm.normalized
[[ $(id MIGRATED_ROOT sealed-warm.normalized) == "$(id MIGRATED_ROOT first-page.normalized)" ]]
echo "MULL coverage seal persists on warm restart: passed"

# Reject duplicate persisted identities rather than silently replacing one.
sqlite3 "$db" 'UPDATE attributes SET value=(SELECT value FROM attributes WHERE object=1 AND attrnum=235) WHERE object=(SELECT min(object) FROM attributes WHERE object>1 AND attrnum=235) AND attrnum=235;'
rc=0
run --readonly < /dev/null > duplicate.log 2>&1 || rc=$?
[[ $rc -eq 2 ]]
grep -Fq 'Invalid MULL identity at object #' duplicate.log
echo "MULL native identity duplicate persisted ID rejected: passed"

# Malformed coverage is diagnosed before the UUID scan. The marker is never
# silently downgraded to an unsealed world.
sqlite3 "$db" "UPDATE attributes SET value=X'3200' WHERE object=0 AND attrnum=236;"
rc=0
run --readonly < /dev/null > invalid-marker.log 2>&1 || rc=$?
[[ $rc -eq 2 ]]
grep -Fq 'Invalid MULL identity at object #0' invalid-marker.log
[[ $(sqlite3 "$db" 'SELECT hex(value) FROM attributes WHERE object=0 AND attrnum=236;') == 3200 ]]
echo "MULL invalid persisted coverage marker rejected: passed"
