# TinyMULL M1.2b: Native REGION objects

Status: draft implementation, issue #3. Full engine CI and mutation audit required before merge.

## Model

Spatial membership uses TinyMUX's existing persisted Zone field, not physical Location or softcode Parent. A REGION is a live wizard-owned THING with the explicit REGION flag. It has no physical contents or exits; it is not a room or a navigable destination. Rooms and nested REGIONs can each have one direct REGION parent. A region root has no zone. Every geographic ancestor must be a live REGION. There may be at most 32 ancestors, including for rooms. Legacy unflagged zones remain native permission/command zones; do not mix them into the spatial hierarchy.

Example (as Wizard; replace numbers with the dbrefs returned by each creation):

```
@create Village
@set #100=REGION
@create Inn
@set #101=REGION
@chzone #101=#100
@dig Common Room
@chzone #102=#101
think mullzonepath(#102)
```

Use @examine and mullzonepath to inspect metadata. The region Thing itself can be located in an administrative room, but neither players nor Wizards enter it in this slice. A deliberately authorized inspection/visit workflow belongs in M1.2c, separate from gameplay movement.

## Guarded changes

- REGION registration, promotion, demotion and spatial @chzone are Wizard-only. Promotion requires an empty, unzoned, Wizard-owned Thing with no zone members or incoming physical home/exit links. Demotion requires detaching all members and the parent. A flagged region cannot be destroyed or marked GOING until demoted.
- Assignment rejects cycles, invalid/GOING parents, legacy intermediates, non-room/non-region members and depth overflow. Reparenting checks descendants, not just the proposed new parent. Scan-based validation is acceptable for rare admin operations, not player movement or topology reads.
- Spatial membership grants no Enter-lock delegated authority or ambient zone commands. Existing legacy zones without REGION involvement retain native behavior.
- Native cloning/default flags cannot silently create a REGION; generic stripped flags preserve explicit REGION. A direct Wizard bit reset is refused while the player owns REGION metadata. Direct chown on a flagged Thing is refused; bulk chown preserves membership and routes REGION ownership to GOD if the destination is mortal.
- Physical exit sources/destinations, homes, teleportation, entry and low-level movement paths refuse REGION targets. Guest and autozone paths cannot assign a player or Thing to a REGION.
- Startup validates native persisted metadata before ordinary reference repair and fails closed on a discovered invalid spatial tree, reporting the first offending dbref. It does not silently rewrite the tree. Ordinary pending destruction of non-region objects is ignored by this check.

## Native representation

REGION uses word 3 bit 0x00080000 (no single-character shorthand). Reviewed the current flag allocation and supported historical T5X/T6H/R7H/P6H conversion mappings; this is a TinyMULL-native extension. Cross-engine export/import does not promise to preserve the flag. Audit non-native conversion and raw database imports before production use. Native SQLite and flatfile persist the existing flag words and Zone field; the smoke fixture is initialized before the test run's export/reload.

Schema 1 topology and ancestry live-reference objects now include the additive boolean `region`. Non-live refs do not. Consumers must tolerate additional fields. The existing ancestry diagnostic is still a native diagnostic: only strict guarded REGION chains may be treated as spatial membership.

## Acceptance gates

The new five-case native fixture covers persisted membership, invalid transitions and legacy separation, descendant depth, movement/deletion/clone protection and a mortal ownership/delegation probe. Local isolated compilation of the actual helpers with mocked native accessors verified promotion, type/permission checks, cycle and depth rejection, bad owner/physical location detection and pending room destruction. The fixture was processed by the native unformat tool. Neither is a substitute for a full JIT/interpreter integration run.

Before declaring M1.2b complete, verify all five individual case verdicts in both CI configurations, inspect other paths that strip wizard ownership or alter raw flags/refs (including player demotion, toad/no-chown and import paths), and test warm SQLite restart in addition to flatfile bootstrap. No production migration, LLM interaction, NPC territorial policy, durable IDs or map editor is implemented here.
