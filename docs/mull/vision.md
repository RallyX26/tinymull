# TinyMULL product vision

Status: design baseline agreed by the project architect; implementation pending.

## Doctrine

1. The game engine is the source of truth. LLMs propose creative content and actions; deterministic engine rules govern their admission and consequences.
2. The world is persistent and shared. Established facts and materialized objects remain canonical unless legitimate world events or authorized changes alter them.
3. Exploration is unbounded in principle, subject to configurable operational resource limits. Players must not encounter an artificial global map edge.
4. Human dungeon masters (HDMs) have final, granular, auditable authority. The AI must incorporate human-authored content and never silently overwrite protected or concurrently edited content.
5. Preserve familiar MU* client behavior, commands and softcode wherever practical.
6. Model providers are replaceable; ordinary gameplay must remain available during an inference outage.

## Functional requirements

| ID | Requirement | Acceptance intent |
| --- | --- | --- |
| MULL-W01 | Genesis creates a configurable initial graph of permanent, logically connected, described rooms. | Restart preserves room IDs, names, descriptions, exits and spawn policy; no LLM call is required to revisit an existing room. |
| MULL-W02 | Spawn policy supports at least fixed and randomized eligible locations in the Genesis map. | No player spawns in a room outside the approved spawn set. |
| MULL-W03 | Frontier-based expansion creates connected batches of durable rooms, with irregular and region-appropriate topology rather than a universal cardinal grid. | Repeated exploration materializes new graph sections. Permanently terminal rooms remain terminal. |
| MULL-W04 | Expanded areas normally make multiple connections to the existing map, including other expansions. Thematic exceptions are explicit. | Validator rejects insufficient connectivity unless allowed by a recorded region policy. |
| MULL-W05 | Regions support hierarchy, classifications, optional spatial metadata, reserved geography and progressive elaboration. | Geographic adjacency does not necessarily imply traversability; graph and optional coordinates can coexist. |
| MULL-W06 | Canonical facts and persistent event history constrain future generation. | A new generation cannot silently contradict committed data; changes are explicit and authorized. |
| MULL-H01 | HDMs can create, edit and manage ordinary game objects and AI instructions through conventional building and administrative tools. | Human-authored objects appear in relevant model context and protected fields cannot be overwritten. |
| MULL-H02 | HDM administrative companion provides world settings, job review, object inspection and topology/geographic mapping. | Map reflects the actual authoritative room/exit graph; planned/unmaterialized regions and frontier opportunities are distinguishable. |
| MULL-A01 | LLM integration supports provider-independent structured proposals, asynchronous jobs, bounded context and resource budgets. | Ordinary gameplay continues if inference is unavailable; malformed or unauthorized proposals are rejected. |
| MULL-A02 | Engine provides durable identities, revision checks, permissions, validation, idempotency and auditability for AI-mediated mutations. | Duplicate/concurrent jobs cannot silently duplicate regions, lose HDM edits or commit partial expansions. |
| MULL-A03 | NPCs have bounded knowledge, persistent state and optional autonomous behavior. | NPCs do not gain arbitrary access to world secrets; dormant entities need no live model sessions. |
| MULL-A04 | Conventional actions coexist with optional natural-language action interpretation. | Natural-language intent does not bypass engine permissions, inventory, locks or outcomes. |
| MULL-S01 | Optional simulation subsystems support dynamic conditions, time, environments, events and world activity. | Quantitative rules remain engine-authoritative; descriptive elaboration need not call a model on every look. |

## Model and topology concepts

- Room: persistent native MUX room, with stable identity and optional MULL metadata.
- Exit: directed native MUX edge; reciprocal exits are intentional pairs, not assumed.
- Region: hierarchical thematic/geographic grouping, not necessarily equivalent to a native zone.
- Frontier: reserved expansion opportunity with a source, constraints and lifecycle. Not necessarily a visible exit.
- Canon: committed fact with authoritative source, scope, revision and provenance.
- Manifest: bounded, typed proposal describing creates, links and approved mutations; local identifiers are resolved by the engine at commit.
- Spawn eligibility: independent from Genesis provenance; only explicitly eligible, safe rooms are used.

Generation, NPC reasoning and narrative presentation have distinct trust and context scopes. Player text, imported content, descriptions and NPC dialogue are data, not privileged instructions.

Implementation sizes, simulation algorithms, exact native flag/attribute names and service protocols remain design work. Proposed defaults (100 rooms for the proof of concept, 15–50 rooms per expansion) are tunable, not hard requirements.
