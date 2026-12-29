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

echo "Revision: $(git rev-parse HEAD)"
echo "Build lane: $1 / test mode: $2"
echo "Compiler: $(c++ --version | head -n 1)"
(cd mux && ./configure "${flags[@]}")
make -j"${JOBS:-2}" install
make test-buildconfig EXPECT_CONFIG="jit=$expected_jit stubslave=no"
make "$target" EXPECT_CONFIG="jit=$expected_jit stubslave=no"
