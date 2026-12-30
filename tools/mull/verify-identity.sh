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
@pcreate IdentityOwner=pass
think [setq(0,create(IdentityRoom,10,r))][attrib_set(#1/id_room,%q0)]
think [setq(0,create(IdentityThing,10))][attrib_set(#1/id_thing,%q0)]
@open IdentityExit
think [setq(0,num(IdentityExit))][attrib_set(#1/id_exit,%q0)]
think [setq(0,clone(v(id_thing),IdentityClone))][attrib_set(#1/id_clone,%q0)]
think MULL_ID_LIMBO:[mullid(#0)]
think MULL_ID_WIZARD:[mullid(#1)]
think MULL_ID_PLAYER:[mullid(num(*IdentityOwner))]
think MULL_ID_ROOM:[mullid(v(id_room))]
think MULL_ID_THING:[mullid(v(id_thing))]
think MULL_ID_EXIT:[mullid(v(id_exit))]
think MULL_ID_CLONE:[mullid(v(id_clone))]
@name [v(id_thing)]=RenamedIdentityThing
@chown [v(id_thing)]=IdentityOwner
@wipe [v(id_thing)]/*
&*MULLIDENTITY [v(id_thing)]=forged
think MULL_ID_EDITED:[mullid(v(id_thing))]
think MULL_ID_BAD:[mullid(IdentityRoom)]
think [setq(0,create(IdentityDoomed,10))][attrib_set(#1/id_doomed,%q0)]
think MULL_ID_DOOMED:[mullid(v(id_doomed))]
think MULL_ID_DOOMED_REF:[v(id_doomed)]
@destroy/instant [v(id_doomed)]
think MULL_ID_DESTROYED:[mullid(v(id_doomed))]
@shutdown
MUX
run < setup.in > setup.log 2>&1
tr -d '\r' < setup.log > setup.normalized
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
@shutdown
MUX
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

# Native dbconvert must preserve UUIDs without treating them as softcode.
query='SELECT object,CAST(value AS TEXT) FROM attributes WHERE attrnum=235 ORDER BY object;'
sqlite3 "$db" "$query" > original.ids
[[ -s original.ids ]]
timeout 90 "$BIN/dbconvert" -d "${db%.sqlite}" -u -o "$WORK/world.flat" > export.log 2>&1
timeout 90 "$BIN/dbconvert" -d "$WORK/ids.d/copy" -l -i "$WORK/world.flat" > import.log 2>&1
sqlite3 "$WORK/ids.d/copy.sqlite" "$query" > copy.ids
diff -u original.ids copy.ids
echo "MULL native identity flatfile export/import: passed"

# Legacy records without IDs remain explicitly unassigned; never silently
# mint a replacement at read or startup. Test on the isolated original DB.
sqlite3 "$db" 'DELETE FROM attributes WHERE object=0 AND attrnum=235;'
printf '%s\n' 'think MULL_ID_LEGACY:[mullid(#0)]' '@shutdown' > legacy.in
run --readonly < legacy.in > legacy.log 2>&1
tr -d '\r' < legacy.log > legacy.normalized
grep -Fxq 'MULL_ID_LEGACY:#-1 MULL ID UNASSIGNED' legacy.normalized
[[ $(sqlite3 "$db" 'SELECT count(*) FROM attributes WHERE object=0 AND attrnum=235;') == 0 ]]
echo "MULL native identity legacy missing ID remains unassigned: passed"

# Reject duplicate persisted identities rather than silently replacing one.
sqlite3 "$db" 'UPDATE attributes SET value=(SELECT value FROM attributes WHERE object=1 AND attrnum=235) WHERE object=(SELECT min(object) FROM attributes WHERE object>1 AND attrnum=235) AND attrnum=235;'
rc=0
run --readonly < /dev/null > duplicate.log 2>&1 || rc=$?
[[ $rc -eq 2 ]]
grep -Fq 'Invalid MULL identity at object #' duplicate.log
echo "MULL native identity duplicate persisted ID rejected: passed"
