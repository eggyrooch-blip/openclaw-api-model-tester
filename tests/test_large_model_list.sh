#!/usr/bin/env bash
# Regression test for issue #1: a large /v1/models response blew up execve()
# with E2BIG ("Argument list too long") because the whole JSON body was passed
# as an environment variable. Payloads must travel over stdin, which has no
# ARG_MAX / MAX_ARG_STRLEN ceiling.
#
# Run: bash tests/test_large_model_list.sh
set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/api-model-tester.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fails=0

pass() { printf '  ok   — %s\n' "$1"; }
fail() { printf '  FAIL — %s\n' "$1"; fails=$((fails + 1)); }

# Pull the live model-parser out of the script so this test tracks the real
# code rather than a copy that can drift. The parser is the heredoc that
# starts at the `cat > "$_PY_SCRIPT"` line.
awk '/^cat > "\$_PY_SCRIPT" << .PYEOF.$/{f=1;next} f&&/^PYEOF$/{exit} f' \
    "$SCRIPT" > "$TMP/parser.py"
[ -s "$TMP/parser.py" ] || { echo "could not extract parser from $SCRIPT"; exit 1; }

# Body sizes: 20000 models (~1.6MB) clears macOS kern.argmax (~1MB) and Linux
# MAX_ARG_STRLEN (128KB) by a wide margin; 1273 matches this repo's headline
# model count and is what the reporter actually hit on Linux.
gen_body() {
  python3 -c '
import json, sys
n = int(sys.argv[1])
print(json.dumps({"data": [
    {"id": f"provider/model-name-padding-{i:06d}", "object": "model", "owned_by": "x"}
    for i in range(n)]}))' "$1"
}

check_count() {
  local n="$1" label="$2" out rc
  out="$(gen_body "$n" | python3 "$TMP/parser.py" 2>&1)"; rc=$?
  # herestring, not a pipe: `set -o pipefail` + grep -q's early exit gives the
  # writer an EPIPE and the whole pipeline reports failure on a successful match.
  if [ "$rc" -ne 0 ]; then
    fail "$label — exit $rc: $(head -1 <<< "$out")"
  elif ! grep -qx "TOTAL:$n" <<< "$out"; then
    fail "$label — expected TOTAL:$n, got: $(grep '^TOTAL:' <<< "$out" || echo '<none>')"
  else
    pass "$label"
  fi
}

echo "== payload size =="
check_count 20000 "20000 models (~1.6MB) parses without E2BIG"
check_count 1273  "1273 models (README headline count) parses"

echo "== error paths still intact =="
out="$(python3 "$TMP/parser.py" 2>&1 <<< "not json at all")"; rc=$?
if [ "$rc" -eq 1 ] && grep -q PARSE_ERROR <<< "$out"; then
  pass "garbage input -> PARSE_ERROR, exit 1"
else
  fail "garbage input -> expected PARSE_ERROR/exit 1, got exit $rc: $out"
fi

out="$(python3 "$TMP/parser.py" 2>&1 <<< '{"data":[]}')"; rc=$?
if [ "$rc" -eq 0 ] && grep -q NO_MODELS <<< "$out"; then
  pass "empty list -> NO_MODELS, exit 0"
else
  fail "empty list -> expected NO_MODELS/exit 0, got exit $rc: $out"
fi

echo "== no payload is passed through the environment =="
# Structural guard: these two variables carry model lists. Passing either as an
# env var on a python3 invocation is exactly the bug this test exists to stop.
if grep -nE '(API_BODY|OC_MODELS)="\$' "$SCRIPT" | grep -q 'python3'; then
  fail "a model-list payload is still passed via env to python3:"
  grep -nE '(API_BODY|OC_MODELS)="\$' "$SCRIPT" | grep 'python3' | sed 's/^/         /'
else
  pass "no model-list payload passed via env to python3"
fi

echo "== script syntax =="
if bash -n "$SCRIPT" 2>/dev/null; then pass "bash -n clean"; else fail "bash -n reported syntax errors"; fi

echo
if [ "$fails" -eq 0 ]; then echo "all checks passed"; else echo "$fails check(s) failed"; fi
exit $(( fails > 0 ))
