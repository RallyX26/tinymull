# TinyMUX upstream baseline

Status: **M0 verified and merged**, within the tested configuration scope.

## Provenance

- Upstream: https://github.com/brazilofmux/tinymux
- Fork: https://github.com/RallyX26/tinymull
- Upstream reference: master
- Pinned commit: `e6db10bb8c920137f1d7287db3d49bd6d7409ae9` (2026-12-09)
- Engine version from `mux/include/_build.h`: 2.14.0.11 ALPHA
- Baseline recorded 2026-12-29.

The upstream tree is explicitly alpha; CI verifies the tested configurations, not production readiness.

## Build and test

Use a fresh checkout, preferably one per configuration. On Debian/Ubuntu, install the build dependencies documented in [upstream platform notes](../building.md) and [installation guide](../../mux/INSTALL.md):

```sh
sudo apt-get update
sudo apt-get install build-essential autoconf automake libtool pkg-config \
  libpcre2-dev libssl-dev sqlite3
```

From the root of a fresh checkout, configure the engine and build the **full** distribution:

```sh
(cd mux && ./configure --enable-realitylvls --enable-wodrealms)
make install
make test-buildconfig EXPECT_CONFIG="jit=no stubslave=no"
make test-smoke
```

For the separate JIT checkout:

```sh
(cd mux && ./configure --enable-realitylvls --enable-wodrealms --enable-jit)
make install
make test-buildconfig EXPECT_CONFIG="jit=yes stubslave=no"
make test-smoke
```

Full upstream regression gate, after install in each appropriate checkout:

```sh
make test EXPECT_CONFIG="jit=no stubslave=no"
# For the JIT checkout, use jit=yes instead.
```

The smoke harness must dispatch every expected test and report zero failures and crashes. Counts vary with configuration. Archive the configuration report, smoke log and any failure artifacts. Report skipped targets and distinguish test failures from toolchain/harness failures. A green smoke-only run is not a full regression run.

Follow [AGENTS.md](../../AGENTS.md), [CONTRIBUTING.md](../../CONTRIBUTING.md) and [generated-files.md](../generated-files.md). In particular, never hand-edit generated files or build only from `mux/src` as a substitute for the 2.14 install.

The CI entry point is `tools/mull/verify-baseline.sh`. In a disposable fresh checkout, use:

```sh
bash tools/mull/verify-baseline.sh interpreter smoke
# In a separate fresh checkout:
bash tools/mull/verify-baseline.sh jit full
```

The proposed GitHub Actions workflow runs the full test target in both lanes and uploads build and suite logs. Workflow execution must be enabled and observed before this is considered validated.

## Candidate seams

Source paths and documentation identified at the pinned commit; validate call paths and invariants with a checkout before changing core behavior.

| Concern | Existing location | Investigation |
| --- | --- | --- |
| Full server build | `Makefile`, `mux/configure.ac`, `mux/Makefile.am` | Retain upstream build initially. |
| Engine and module boundaries | `mux/modules/engine/engine_com.cpp`, `mux/include/modules.h`, `docs/design-libmux-modules.md` | Server event interface includes startup, shutdown, connection and object lifecycle events. Need movement and mutation/event coverage; do not assume current hooks cover them. |
| Native object graph | `mux/include/db.h`, `mux/modules/engine/db.cpp`, `create.cpp`, `move.cpp` | Reuse room/exit/thing/player types and permissions. Audit object identities and recycling. |
| Flags and attributes | `mux/include/flags.h`, `mux/include/attrs.h`, `mux/modules/engine/flags.cpp`, `db.cpp` | Determine bit/attribute capacity and storage compatibility before reserving names or IDs. |
| SQLite persistence | `mux/include/sqlitedb.h`, `mux/modules/engine/sqlitedb.cpp`, `attrcache.cpp` | Transaction APIs are present; prove rollback of both persistent and in-memory state and defer externally visible events until commit. |
| Routing | `docs/design-routing.md` and actual routing implementation | Assess locks, zone boundaries, cache invalidation and graph scale. |
| Content engineering | `docs/design-worldbuilder.md` | Reuse its declarative spec, identity, diff and three-way reconciliation ideas; do not inherit telnet as the privileged AI write boundary. |
| Tests | `testcases/`, `tests/`, root `Makefile` | Add tests alongside existing harnesses. Prove interpreter/JIT parity where relevant. |

## Licensing and attribution checkpoints

The upstream root [LICENSE](../../LICENSE) describes Artistic License 1.0 and the revised TinyMUD terms; [debian/copyright](../../debian/copyright) is the upstream per-file manifest. Retain the notices and review component-specific license obligations before distributing modified binaries. In particular, the Artistic License asks for prominent how/when modification notices in changed upstream files and satisfaction of its redistribution conditions. Retain public source for changes, preserve attribution, and do not present TinyMULL as an official upstream release. This is an engineering compliance checklist, not a legal opinion.

## Current validation record

| Configuration | Build | Smoke | Full test |
| --- | --- | --- | --- |
| Interpreter / no stubslave | Run 3 succeeded | All three smoke targets passed | 30 passed, 7 skipped, 0 failed |
| JIT / no stubslave | Run 3 succeeded | All three smoke targets passed | 31 passed, 6 skipped, 0 failed |

[CI run 1](https://github.com/RallyX26/tinymull/actions/runs/52548562735) reached configure successfully in both lanes, then failed during automatic regeneration (`lib/Makefile.am:47` and `modules/engine/Makefile.am:53`: `endif without if`). Git checkouts do not preserve dependency modification-time order, so Make attempted to regenerate committed autotools files; raw GNU make `ifneq` conditionals in upstream inputs were rejected by Automake. The baseline runner now normalizes only the timestamps of the checked-in generated artifacts to use them as shipped. It changes no generated content, skips no actual build/test target and does not repair the upstream generator inputs. Regenerate and review actual generator-input changes separately per upstream guidance. [CI run 2](https://github.com/RallyX26/tinymull/actions/runs/52549336880) verified this workaround; both engine builds succeeded. The interpreter-only smoke failures are traced to stale upstream test expectations for the `astbench` function, whose non-JIT report is `jit=declined ratio=n/a` instead of numeric JIT timings. TinyMULL [issue #2](https://github.com/RallyX26/tinymull/issues/2) tracks the targeted test correction. The test now distinguishes JIT availability using the existing `jitstats()`-based detection pattern, retaining the numeric JIT form checks. [CI run 3](https://github.com/RallyX26/tinymull/actions/runs/52554140524) verified the test correction in both lanes; [PR #1](https://github.com/RallyX26/tinymull/pull/1) merged at `5dadc9bc384465be267b334e9de64eb992b9c50f`. The tested PR head was `1bb44fde0a45afe57dc96669538afa65193c9033`; the tested merge revision was `b7793fea70cb5200f01b7491ac6ed32b7caac330`. The skipped targets in run 2 were due to disabled stubslave/NLS, unavailable RISC-V cross-compiler, and (interpreter only) disabled JIT; no skips were added by TinyMULL.

Initial remote clone in the development environment failed HTTPS certificate validation; source was inspected through the authorized GitHub connector instead. No TLS validation bypass was used. M0 is complete within the above configuration scope.
