#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP_ROOT=$(mktemp -d)
export PFWD_REGISTRY="$TMP_ROOT/registry.json"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

"$ROOT/bin/pfwd" add api 8080 127.0.0.1 3000 >/dev/null
"$ROOT/bin/pfwd" add db 5433 127.0.0.1 5432 >/dev/null

[[ -f $PFWD_REGISTRY ]] || fail "registry file missing"
grep -q '"name":"api"' "$PFWD_REGISTRY" || fail "api entry missing"
grep -q '"local_port":8080' "$PFWD_REGISTRY" || fail "local port missing"

if "$ROOT/bin/pfwd" add api2 8080 127.0.0.1 3001 >/dev/null 2>&1; then
  fail "duplicate local port accepted"
fi

if "$ROOT/bin/pfwd" add api 9090 127.0.0.1 3001 >/dev/null 2>&1; then
  fail "duplicate name accepted"
fi

"$ROOT/bin/pfwd" check >/dev/null
"$ROOT/bin/pfwd" list | grep -q '^api' || fail "api not listed"
"$ROOT/bin/pfwd" remove api >/dev/null
if grep -q '"name":"api"' "$PFWD_REGISTRY"; then
  fail "api entry not removed"
fi
"$ROOT/bin/pfwd" check >/dev/null

printf 'ok\n'
