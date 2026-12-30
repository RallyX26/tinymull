#!/usr/bin/env bash
# Real engine integration test: guarded lifecycle, shutdown, SQLite warm load,
# and refusal to boot with a corrupt imported REGION tree.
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
mkdir region.d logs text
ln -s "$BIN" bin
cp "$ROOT/mux/game/alias.conf" "$ROOT/mux/game/compat.conf" .
cat > region.conf <<'CONF'
input_database region.d/region.db
output_database region.d/region.db.new
crash_database region.d/region.db.CRASH
mail_database region.d/mail.db
comsys_database region.d/comsys.db
port 2860
mud_name RegionTest
command_quota_increment 10000
command_quota_max 10000
player_queue_limit 100000
include alias.conf
include compat.conf
CONF

export LD_LIBRARY_PATH="$BIN"
run() {
    timeout 90 "$BIN/muxscript" -g . -c region.conf "$@"
}

# First process creates and persists actual native objects. Keep explicit
# markers, not just a successful process exit (softcode errors can be nonfatal).
# The &attribute command stores raw softcode, so evaluate with think/setq and
# attrib_set instead. This is the same proven pattern as mull_region_fn.mux.
cat > setup.in <<'MUX'
@pcreate RegionOwner=pass
@pcreate RegionMortal=pass
think [setq(0,num(*RegionOwner))][attrib_set(#1/mull_owner,%q0)]
think [setq(0,num(*RegionMortal))][attrib_set(#1/mull_mortal,%q0)]
@set [v(mull_owner)]=WIZARD
think [setq(0,create(RegionRoot,10))][attrib_set(#1/mull_root,%q0)]
think [setq(0,create(RegionChild,10))][attrib_set(#1/mull_child,%q0)]
think [setq(0,create(RegionRoom,10,r))][attrib_set(#1/mull_room,%q0)]
think [setq(0,create(RegionProbe,10))][attrib_set(#1/mull_probe,%q0)]
@chown [v(mull_root)]=RegionOwner
@chown [v(mull_room)]=RegionOwner
@set [v(mull_root)]=REGION
@set [v(mull_child)]=REGION
@chzone [v(mull_child)]=[v(mull_root)]
@chzone [v(mull_room)]=[v(mull_child)]
think [setq(0,loc(v(mull_probe)))][attrib_set(#1/mull_priorloc,%q0)]
think [setq(0,config(player_starting_room))][attrib_set(#1/mull_priorspawn,%q0)]
think MULL_REGION_FIXTURE:[isdbref(v(mull_owner))][isdbref(v(mull_mortal))][isdbref(v(mull_root))][isdbref(v(mull_child))][isdbref(v(mull_room))][isdbref(v(mull_probe))][hasflag(v(mull_root),REGION)][hasflag(v(mull_child),REGION)][strmatch(zone(v(mull_child)),v(mull_root))][strmatch(zone(v(mull_room)),v(mull_child))][strmatch(owner(v(mull_root)),v(mull_owner))][strmatch(owner(v(mull_room)),v(mull_owner))]
@set [v(mull_owner)]=!WIZARD
@set [v(mull_owner)]=GOING
@toad/no_chown [v(mull_owner)]
@toad [v(mull_owner)]=[v(mull_mortal)]
@destroy/instant [v(mull_owner)]
@fixdb/owner [v(mull_root)]=[v(mull_mortal)]
@fixdb/location [v(mull_probe)]=[v(mull_root)]
@fixdb/contents [v(mull_root)]=[v(mull_child)]
@admin player_starting_room=[v(mull_root)]
think MULL_REGION_GUARDS:[hasflag(v(mull_root),REGION)][hasflag(v(mull_child),REGION)][strmatch(zone(v(mull_child)),v(mull_root))][strmatch(zone(v(mull_room)),v(mull_child))][strmatch(owner(v(mull_root)),v(mull_owner))][strmatch(owner(v(mull_room)),v(mull_owner))][hasflag(v(mull_owner),WIZARD)][not(hasflag(v(mull_owner),GOING))][strmatch(type(v(mull_owner)),PLAYER)][strmatch(loc(v(mull_probe)),v(mull_priorloc))][not(words(lcon(v(mull_root))))][strmatch(config(player_starting_room),v(mull_priorspawn))]
@chownall [v(mull_owner)]=[v(mull_mortal)]
@set [v(mull_owner)]=!WIZARD
think MULL_REGION_TRANSFER:[hasflag(v(mull_root),REGION)][hasflag(v(mull_child),REGION)][strmatch(zone(v(mull_child)),v(mull_root))][strmatch(zone(v(mull_room)),v(mull_child))][strmatch(owner(v(mull_root)),#1)][strmatch(owner(v(mull_room)),v(mull_mortal))][not(hasflag(v(mull_owner),WIZARD))][strmatch(json_query(mullzonepath(v(mull_room)),get,$.status),ok)][eq(json_query(mullzonepath(v(mull_room)),size,$.ancestors),2)][strmatch(json_query(mullzonepath(v(mull_room)),type,strcat($.ancestors,chr(91),0,chr(93),.region)),true)]
@shutdown
MUX

run < setup.in > setup.log 2>&1
tr -d '\r' < setup.log > setup.normalized
grep -Fxq 'MULL_REGION_FIXTURE:111111111111' setup.normalized
grep -Fxq 'MULL_REGION_GUARDS:111111111111' setup.normalized
grep -Fxq 'MULL_REGION_TRANSFER:1111111111' setup.normalized
grep -Fq 'Cannot demote a Wizard who owns REGION metadata.' setup.log
[[ $(grep -Fc 'Transfer REGION ownership before toading this player.' setup.log) -ge 2 ]]
grep -Fq 'Transfer REGION ownership before destroying this player.' setup.log
[[ $(grep -Fc 'Raw REGION changes are not permitted.' setup.log) -ge 3 ]]
grep -Fq 'A REGION is not a physical game location or guest template.' setup.log
echo "REGION ownership, raw repair and configuration guards: passed"

# The second process must load the populated SQLite database rather than
# accidentally starting with a fresh/flatfile world.
dbs=(region.d/*.sqlite)
[[ ${#dbs[@]} -eq 1 && -f "${dbs[0]}" ]]
db="${dbs[0]}"
cat > warm.in <<'MUX'
think MULL_REGION_VISIT_BEFORE:[loc(me)]
@mullregion roots=0
@mullregion [v(mull_root)]
@mullregion [v(mull_child)]
think MULL_REGION_VISIT_AFTER:[loc(me)]
think MULL_REGION_WARM:[hasflag(v(mull_root),REGION)][hasflag(v(mull_child),REGION)][strmatch(zone(v(mull_child)),v(mull_root))][strmatch(zone(v(mull_room)),v(mull_child))][strmatch(owner(v(mull_root)),#1)][strmatch(owner(v(mull_room)),v(mull_mortal))][not(hasflag(v(mull_owner),WIZARD))][strmatch(json_query(mullzonepath(v(mull_room)),get,$.status),ok)][eq(json_query(mullzonepath(v(mull_room)),size,$.ancestors),2)][strmatch(json_query(mullzonepath(v(mull_room)),type,strcat($.ancestors,chr(91),0,chr(93),.region)),true)]
@shutdown
MUX
run --readonly < warm.in > warm.log 2>&1
grep -Fq 'Warm-started from SQLite database' warm.log
tr -d '\r' < warm.log > warm.normalized
grep -Fxq 'MULL_REGION_WARM:1111111111' warm.normalized
echo "REGION native SQLite shutdown / warm reload: passed"
# The human-facing browser uses the same native read page. Confirm actual
# root, child and room names on warm data, and that visiting does not move #1.
grep -Fq 'Region inspection: root list' warm.normalized
grep -Fq 'Region inspection: RegionRoot (#' warm.normalized
grep -Fq 'Region: RegionChild (#' warm.normalized
grep -Fq 'Region inspection: RegionChild (#' warm.normalized
grep -Fq 'Parent: RegionRoot (#' warm.normalized
grep -Fq 'Room: RegionRoom (#' warm.normalized
before=$(grep '^MULL_REGION_VISIT_BEFORE:' warm.normalized)
after=$(grep '^MULL_REGION_VISIT_AFTER:' warm.normalized)
[[ ${before#*:} == "${after#*:}" ]]
echo "REGION Wizard virtual visit / native browser: passed"

# This last adversarial test intentionally corrupts only the disposable
# test database, as an invalid offline import or raw SQL edit might do.
# There must be exactly one root REGION; make its parent point to itself.
[[ $(sqlite3 "$db" 'SELECT count(*) FROM objects WHERE (flags3 & 524288) != 0 AND zone = -1;') == 1 ]]
sqlite3 "$db" 'UPDATE objects SET zone=dbref WHERE (flags3 & 524288) != 0 AND zone = -1;'
rc=0
run --readonly < /dev/null > corrupt.log 2>&1 || rc=$?
[[ $rc -eq 2 ]]
grep -Fq 'Invalid REGION metadata at object #' corrupt.log
[[ $(sqlite3 "$db" 'SELECT count(*) FROM objects WHERE (flags3 & 524288) != 0 AND zone = dbref;') == 1 ]]
echo "REGION invalid persisted hierarchy: rejected without silent repair"
