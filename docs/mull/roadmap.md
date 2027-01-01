# TinyMULL roadmap

Milestones are ordered engineering gates, not promises of specific dates.

| Milestone | Deliverable | Exit criteria |
| --- | --- | --- |
| M0 | Build baseline, repository infrastructure, architectural doctrine | Reproducible documented build, smoke and regression results with configuration and failure details; unchanged upstream core; upstream attribution retained. |
| M1 | Minimal authoritative MULL boundary | Authenticated read-only topology snapshot; typed mutation boundary and validation tested using a deterministic fake Director before a real model is involved. |
| M2 | Director orchestration | Provider abstraction, bounded async jobs, proposal schema, retries, diagnostics and failure isolation. |
| M3 | Genesis | A validated, permanent initial world with eligible spawn policies and coherent regions. |
| M4 | Cartographer | HDM can inspect true topology, metadata and candidate frontiers, and make authorized edits. |
| M5 | Frontier | Repeatable multi-attachment graph expansions, duplicate job prevention, stale revision rejection and restart durability. |
| M6 | Population | NPC state, schedules, bounded memory and LLM-driven engagement. |
| M7 | Interaction | Dynamic descriptions and authorized natural-language action resolution. |
| M8 | Living world | Optional temporal, environmental, economic and faction simulation. |

## M0 work plan

- [x] Locate the fork and pin the exact upstream commit.
- [x] Record product doctrine and candidate native integration seams.
- [x] Establish Linux CI and inspect its results.
- [x] Record complete build, smoke and regression results.
- [x] Decide the smallest M1 integration slice after runtime verification: [native topology read probe](topology-read.md) (issue #5).
- [ ] Establish incremental rebranding and migration plan; preserve original notices.

## M1 engineering slices

- [x] M1.1: [native topology read probe](topology-read.md), PR #8 merged and master CI green.
- [x] M1.2a: [bounded native zone ancestry preflight](region-ancestry.md), PR #9 merged; both CI configurations passed.
- [x] M1.2b: [REGION flag compatibility, strict guarded membership and administrative lifecycle](regions.md), PR #10 merged; run #12 verified ownership guards, SQLite restart and corrupt-hierarchy rejection (issue #3).
- [x] M1.2c: [REGION administrative inspection and virtual visits](region-inspection.md), PR #11 merged after run #14 verified both CI lanes (issue #3).
- [x] M1.3a: [native object UUID allocation and read probe](object-identities.md), PR #12 merged after [run #16](https://github.com/RallyX26/tinymull/actions/runs/52792606013) verified both engine configurations and all identity lifecycle gates.
- [x] M1.3b1: [bounded explicit legacy migration and persistent coverage seal](identity-migration.md), PR #13 merged after [run #18](https://github.com/RallyX26/tinymull/actions/runs/52819559588) verified both configurations and all nine identity/migration gates.
- [x] M1.3b2: [versioned topology identity contract and reverse lookup](topology-identity.md), PR #14 merged after [run #20](https://github.com/RallyX26/tinymull/actions/runs/52822495528) verified both engine configurations.
- [x] M1.4a: [room membership revisions and typed read-only preflight](room-revisions.md), PR #15 merged after [run #22](https://github.com/RallyX26/tinymull/actions/runs/52825806761) passed both configurations.
- [x] M1.4b: [native single-room membership compare-and-set](room-mutation.md), PR #16 merged after [run #24](https://github.com/RallyX26/tinymull/actions/runs/52828893963) verified both configurations, storage and error-injection gates.
- [x] M1.5a: [versioned service envelope and capability dispatcher](director-protocol.md), PR #18 merged after run #26 passed both configurations.
- [x] M1.5b: [read-only native service and client](read-socket.md), PR #19 merged after run #28 passed both configurations.
- [x] M2 prototype: [read-only deterministic Director scout](director-scout.md), PR #20 merged after CI run #30 passed both lanes.
- [x] [Structured expansion manifest](expansion-manifest.md), PR #21 merged after CI run #32 passed both lanes.
- [x] Storage-only staged batch primitive, PR #22 merged after CI run #34 passed both configurations.
- [x] [Opt-in live batch diagnostic](live-batch-diagnostic.md): PR #23 merged after CI run #36 passed both configurations.
- [ ] [Opt-in Director bridge](director-bridge.md): deterministic client creates the fixed bridge through local IPC; pending CI.
- [ ] Materialize validated Director manifests with full native policy, topology revisions, and authenticated submission.
- [ ] Authenticated typed mutation adapter and deterministic Director materialization; replay/audit as needed for reliable retries.

## Initial vertical slice

Start with a small test world served by the real engine and a deterministic Director stub. Ask it to materialize a proposed region with multiple connections, reject an invalid or stale proposal, restart the engine and verify identity and connectivity. Add a real LLM only once the engine-side contract is dependable. This avoids conflating generative quality with persistence or permissions defects.

## Workflow

Keep changes narrow, use topic branches and reviewable PRs, and link design records to implementation. Keep upstream synchronization explicit. Changes to engine behavior need targeted tests and a recorded smoke result; don't rename everything or modify generated sources just to establish the fork.

Issues are enabled; the repository backlog is authoritative.
