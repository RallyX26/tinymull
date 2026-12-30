#!/usr/bin/env bash
# Build the transport-independent MULL protocol test without engine/SQLite.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"${CXX:-c++}" -std=c++17 -Wall -Wextra -Werror -pedantic \
    -I mux/include tests/mull/test_protocol.cpp -o "$work/test_protocol"
"$work/test_protocol"
