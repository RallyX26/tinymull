#!/usr/bin/env bash
# TinyMULL upstream baseline runner. Execute in a disposable fresh checkout.
set -euo pipefail

if [[ $# != 2 ]]; then
    echo "Usage: $0 {interpreter|jit} {smoke|full}" >&2
    exit 2
fi

flags=(--enable-realitylvls --enable-wodrealms)
case "$1" in
    interpreter) expected_jit=no ;;
    jit) flags+=(--enable-jit); expected_jit=yes ;;
    *) echo "Invalid build lane: $1" >&2; exit 2 ;;
esac
case "$2" in
    smoke) target=test-smoke ;;
    full) target=test ;;
    *) echo "Invalid test mode: $2" >&2; exit 2 ;;
esac

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
if [[ -e mux/Makefile || -e mux/config.status ]]; then
    echo "A prior configuration exists. Use a fresh checkout for each lane." >&2
    exit 2
fi

# Git checkout does not preserve the generation order of autotools/Ragel
# source and output mtimes. The committed generated artifacts are the
# baseline, not files to regenerate on a runner with a different toolchain.
# This specifically avoids incidental regeneration of the upstream 2.14
# Makefile.am files, which currently fails in automake on raw make ifneq.
# Touching does not change their tracked contents. Changes to generator
# inputs still require regeneration and review under upstream guidelines.
touch mux/aclocal.m4
touch mux/configure
git ls-files -z 'mux/*Makefile.in' 'mux/*autoconf.h.in' | xargs -0 touch
touch mux/lib/color_ops.c mux/lib/date_scan.cpp \
      mux/modules/engine/art_scan.cpp mux/modules/engine/ast_scan.cpp \
      mux/muxescape/muxescape.cpp

echo "Revision: $(git rev-parse HEAD)"
echo "Build lane: $1 / test mode: $2"
echo "Compiler: $(c++ --version | head -n 1)"
(cd mux && ./configure "${flags[@]}")
make -j"${JOBS:-2}" install
make test-buildconfig EXPECT_CONFIG="jit=$expected_jit stubslave=no"
make "$target" EXPECT_CONFIG="jit=$expected_jit stubslave=no"

# Versioned service envelope/capability dispatcher (no external service enabled).
bash tools/mull/verify-protocol.sh

# Director graph and bounded pagination tests.
python3 -m unittest discover -s tests/director -v

# Real engine read-only local socket (Linux only).
if [[ $(uname -s) == Linux ]]; then
    python3 tools/mull/verify-ipc.py
    python3 tools/mull/verify-director-bridge.py
fi

# Dedicated native SQLite lifecycle check (not just the flatfile smoke corpus).
bash tools/mull/verify-region-restart.sh

# Native atomic bridge diagnostic, rollback, movement and restart.
python3 tools/mull/verify-live-batch.py

# Dedicated native object identity lifecycle and flatfile transport gate.
bash tools/mull/verify-identity.sh
