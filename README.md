# TinyMULL

**A Multiple User experience powered by an LLM.**

TinyMULL is an experimental fork of [TinyMUX](https://github.com/brazilofmux/tinymux) intended to create persistent, collaboratively authored, AI-directed text worlds that expand as their players explore.

The LLM has creative authority within its permissions; the game engine has authoritative control over state. Human dungeon masters retain ultimate authority.

## Project status

Milestone M1: native world integration. The [M0 baseline](docs/mull/baseline.md) passed both tested CI lanes. This repository is derived from TinyMUX 2.14 alpha and is **not ready for production deployment**. No TinyMULL gameplay extensions are implemented yet.

- [Vision and product requirements](docs/mull/vision.md)
- [Technical baseline and development procedure](docs/mull/baseline.md)
- [Development roadmap](docs/mull/roadmap.md)
- [Native topology read probe](docs/mull/topology-read.md)
- [Architecture decision record 0001](docs/mull/adr/0001-engine-authority.md)
- [Upstream contribution guidelines](AGENTS.md)

## Upstream and licensing

TinyMULL is a modified distribution of TinyMUX, not an official TinyMUX release. The original source, history and copyright notices are retained. See [LICENSE](LICENSE), [LICENSE-UNICODE](LICENSE-UNICODE) and [debian/copyright](debian/copyright) for the applicable terms and component-specific notices.

Development targets a pinned TinyMUX 2.14 upstream baseline initially; the server's existing executable names and build system are unchanged during M0.
