#!/usr/bin/env bash
# test/test.sh — publishing-style runner that enumerates test/activate/*/
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"

# Link plugin under test (Publishing guide style)
mise plugins link dotenv-sops "$repo" --force

# Tools required for assertions
need() { command -v "$1" >/dev/null 2>&1 || {
  echo "ERROR: $1 not found"
  exit 2
}; }
need jq
need yq # for expected.yaml → JSON

# Default envs for tests (can be overridden per-case via env.sh if needed)
export MISE_TRUSTED_CONFIG_PATHS="$here"
export MISE_ENV="dev,prod"
export MISE_TOOL_OPTS__SEP="__"

pass=0
fail=0

# Enumerate activate testcases
for case_dir in "$here/activate"/*/; do
  [ -d "$case_dir" ] || continue
  name="$(basename "$case_dir")"
  echo "==> CASE: $name"

  # Sanity: required files
  [ -f "$case_dir/mise.toml" ] || {
    echo "  [FAIL] missing mise.toml"
    ((++fail))
    continue
  }
  [ -f "$case_dir/expected.yaml" ] || {
    echo "  [FAIL] missing expected.yaml"
    ((++fail))
    continue
  }

  pushd "$case_dir" >/dev/null

  # Run: activate backend should kick in for mise env -J
  json="$(mise env -J)" || {
    echo "  [FAIL] mise env -J failed"
    ((++fail))
    popd >/dev/null
    continue
  }

  # Normalize expected to JSON object: { "KEY": "VAL", ... }
  expected_json="$(yq -o=json '.' expected.yaml)"

  # Compare only keys present in expected
  mismatches=0
  while IFS= read -r key; do
    exp_val="$(echo "$expected_json" | jq -r --arg k "$key" '.[$k]')"
    got_val="$(echo "$json" | jq -r --arg k "$key" '.[$k] // empty')"
    if [ "$got_val" != "$exp_val" ]; then
      echo "  [MISMATCH] $key: got='$got_val' expected='$exp_val'"
      mismatches=1
    fi
  done < <(echo "$expected_json" | jq -r 'keys[]')

  if [ "$mismatches" -eq 0 ]; then
    echo "  [OK]"
    ((++pass))
  else
    echo "  [FAIL]"
    ((++fail))
  fi

  popd >/dev/null
done

echo
echo "Summary: pass=$pass fail=$fail"
[ "$fail" -eq 0 ] || exit 1
