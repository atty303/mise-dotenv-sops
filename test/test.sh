#!/usr/bin/env bash
# test/test.sh — publishing-style runner that enumerates test/activate/*/
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"

# Link plugin under test
mise plugins link dotenv-sops "$repo" --force
trap 'mise plugins uninstall dotenv-sops' EXIT

export MISE_TRUSTED_CONFIG_PATHS="${MISE_TRUSTED_CONFIG_PATHS-${here}}"

pass=0
fail=0

for case_yaml in "$here"/*/*/expected.yaml; do
  case_dir=$(dirname "$case_yaml")
  [ -d "$case_dir" ] || continue
  name="$(basename "$(dirname "$case_dir")")/$(basename "$case_dir")"
  echo "==> CASE: $name"

  pushd "$case_dir" >/dev/null

  mise install --yes --quiet

  MISE_TOOL_OPTS__LOG=1 mise env >/dev/null

  json="$(mise env -J)" || {
    echo "  [FAIL] mise env -J failed"
    ((++fail))
    mise doctor || true
    popd >/dev/null
    continue
  }

  # Normalize expected to JSON object: { "KEY": "VAL", ... }
  expected_json="$(yq -o json '. // {}' expected.yaml)"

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
    mise doctor || true
  fi

  popd >/dev/null
done

echo
echo "Summary: pass=$pass fail=$fail"
[ "$fail" -eq 0 ] || exit 1
