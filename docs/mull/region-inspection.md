# TinyMULL M1.2c: Region inspection and administrative visits

Status: implementation candidate (issue #3); native engine CI required before merge.

## Administrative visit

A geographical REGION is not a room, even for a Wizard. Instead of changing a Wizard's physical Location or adding them to the REGION Thing's Contents, an explicit virtual visit displays its direct child regions, member rooms and parent. The Wizard stays in their existing room. There is no persisted browsing context, no lock evaluation, no movement hooks, and no ambient zone delegation. Use ordinary Wizard commands such as `@examine` and `@chzone` against the shown dbrefs for actual edits, and teleport into a *room* when physical presence is needed.

```
@mullregion roots
@mullregion #123
@mullregion #123=256
```

No argument means the root list. An optional decimal cursor after "=" resumes at the displayed next-page cursor. Names in the command output are for human convenience; actual references are numeric dbrefs. Querying a legacy zone or ordinary room as a REGION is rejected. Real player/Wizard entrance, links and homes into REGION objects remain prohibited. A future persistent administrative session context can be designed independently if needed; this iteration deliberately has no such state.

## Native read contract

`mullregionmembers(subject,cursor,limit)` is Wizard-only and accepts the literal selector `roots` (case-insensitive) or a strict in-range decimal REGION dbref (optional # prefix). It returns schema-1 JSON, e.g.:

```json
{"schema":1,"subject":{"dbref":123,"state":"live","kind":"thing","region":true,"created":1798531200},"parent":{"dbref":-1,"state":"none"},"cursor":0,"next":256,"db_top":500,"scanned":256,"records":[{"dbref":124,"state":"live","kind":"room","region":false,"created":1798531201}]}
```

- `roots` selects only live root REGIONs with Zone=NOTHING, not ordinary unzoned objects. Both subject and parent are JSON null in the root listing. For a selected REGION, parent uses the native reference shape (state none for a root).
- Direct members are live rooms or live explicitly flagged REGION Things with Zone equal to the subject. No recursive descendant enumeration, physical contents, exits, descriptions, locks or arbitrary attributes. The caller may descend child regions and use `mullzonepath` to walk upward.
- Cursor is an unsigned decimal slot index from 0 through observed db_top. Limit is the maximum number of slots examined (1–256), not number of returned matches. At most 32 records are returned; when the result cap is reached, next is the next *unexamined* slot. `next:null` means the end. An empty page can be nonterminal.
- Parent ancestry is checked using the strict live REGION and eligible-owner predicate. Invalid selected region, hierarchy, or discovered member returns an explicit error; no partially successful page. Pending-destruction non-REGION objects are omitted. This is not a full-world integrity audit.
- Invalid input returns `#-1 INVALID REGION SUBJECT` or `#-1 INVALID REGION PAGE`. Invalid hierarchy/member returns `#-1 INVALID REGION HIERARCHY` or `#-1 INVALID REGION MEMBER`. Output buffer overflow fails instead of emitting partial JSON.

The native implementation shares one fixed-size, bounded page primitive between the function and human command. It takes no index or storage dependencies and does not scan the whole database per call. Sparse large worlds still require multiple pages. A page is a live observation, not a multi-page transactional snapshot: concurrent edits can affect subsequent pages. Creation times and dbrefs are not durable unique identity tokens. Do not expose this probe as an unauthenticated or player-visible map endpoint.

## Acceptance

Five native smoke cases cover direct vs nested members, roots and sparse slots, exact 32-record cap/continuation and terminal pages, invalid subjects/arguments, live reparenting, unchanged physical location, and mortal denial. The dedicated SQLite warm-restart fixture additionally exercises the actual Wizard command's displayed parent/child/room names and checks that the Wizard's location remains unchanged. Both CI configurations must pass and individual verdicts must be examined. This slice does not add NPC territorial movement, typed remote mutations, a Director or web map.
