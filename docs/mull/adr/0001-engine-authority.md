# ADR 0001: Engine authority and separation of creative services

- Status: Accepted architectural direction; protocol and implementation pending
- Date: 2026-12-29

## Context

TinyMULL must expand a persistent multiplayer world while supporting human builders, inference outages, simultaneous players and changing models. The upstream engine owns native objects and gameplay semantics.

## Decision

- **TinyMULL Core**: authoritative engine state, permission and rule evaluation, typed queries/mutations, validation, concurrency control, audit/event emission.
- **MULL Director**: external model orchestration, bounded context retrieval, world and NPC proposals, retries and scheduling.
- **MULL Control**: lightweight HDM administrative companion, including cartography and job oversight.

Core is the sole authority for committed state. Director and Control use authenticated structured interfaces; neither directly mutates SQLite, impersonates a wizard through an ordinary client, nor executes arbitrary model-produced softcode. Text originating from models, players and objects is treated as untrusted data. Any executable behavior must use explicit trusted mechanisms and review.

The engine must remain responsive during inference. A generation or action job captures revision preconditions and is committed only if current state, authority and validation permit it. Stable identities must protect against recycled native dbrefs. Logical transactions require both in-memory and persistent consistency; notifications and derived events are emitted only after successful commit. Failed or stale proposals can be retried or replanned without silently overwriting human edits.

The initial boundary should be proven with deterministic fixtures and a fake Director before any vendor-specific model integration. Exact transport, application language, metadata schema and transaction implementation are deliberately not fixed by this ADR.

## Alternatives rejected

- LLM as the sole game-state authority: not reliable for persistence or concurrency.
- Model-generated admin commands: difficult to validate and reconcile safely, and risks executing arbitrary softcode.
- Director directly writing SQLite: can bypass engine caches, permission checks and invariants.
- Require inference for every normal action: poor latency, cost and availability.

## Consequences

There is more up-front integration work than a chatbot-style interface. In return, the world remains independently playable and testable. Existing TinyMUX object/permission semantics and upstream infrastructure are preferred where suitable; novel mechanisms are added only where needed.
