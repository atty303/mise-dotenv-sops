#!/usr/bin/env bash
# test/test.sh — publishing-style runner that enumerates test/activate/*/
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"

# Link plugin under test
mise plugins link dotenv-sops "$repo" --force
trap 'mise plugins uninstall dotenv-sops' EXIT

export MISE_TRUSTED_CONFIG_PATHS="${MISE_TRUSTED_CONFIG_PATHS-${here}}"

export OUTER_ENV="outer"

pass=0
fail=0

for case_yaml in "$here"/*/*/expected.yaml; do
  case_dir=$(dirname "$case_yaml")
  [ -d "$case_dir" ] || continue
  name="$(basename "$(dirname "$case_dir")")/$(basename "$case_dir")"
  case_desc="$(yq -r '(.name // "") | tostring' "$case_yaml" || echo "")"
  if [[ -n $case_desc && $case_desc != "null" ]]; then
    echo "==> CASE: $name - $case_desc"
  else
    echo "==> CASE: $name"
  fi

  pushd "$case_dir" >/dev/null

  # Set MISE_ENV per case directory; if not present, unset it
  if [[ $case_dir == *"MISE_ENV="* ]]; then
    IFS='/' read -r -a __parts <<<"$case_dir"
    for __p in "${__parts[@]}"; do
      if [[ $__p == *MISE_ENV=* ]]; then
        export MISE_ENV="${__p#*MISE_ENV=}"
        break
      fi
    done
  else
    unset MISE_ENV || true
  fi

  # Normalize expected to JSON object: { "KEY": "VAL", ... }
  expected_json="$(yq -o json '. // {}' expected.yaml)"

  key_ref="$(echo "$expected_json" | jq -r '.sops.key.file // empty')"
  if [[ -n $key_ref ]]; then
    MISE_SOPS_AGE_KEY="$(grep -v '^#' "$case_dir"/"$key_ref")"
    export MISE_SOPS_AGE_KEY
  else
    unset MISE_SOPS_AGE_KEY
  fi

  key_file="$(echo "$expected_json" | jq -r '.sops.key_file // empty')"
  if [[ -n $key_file ]]; then
    MISE_SOPS_AGE_KEY_FILE="$key_file"
    export MISE_SOPS_AGE_KEY_FILE
  else
    unset MISE_SOPS_AGE_KEY_FILE
  fi

  json="$(mise env -J)" || {
    echo "  [FAIL] mise env -J failed"
    ((++fail))
    mise doctor || true
    popd >/dev/null
    continue
  }

  # Compare only keys present in expected
  mismatches=0
  while IFS= read -r key; do
    exp_val="$(echo "$expected_json" | jq -r --arg k "$key" '.expected[$k]')"
    got_val="$(echo "$json" | jq -r --arg k "$key" '.[$k] // empty')"
    if [ "$got_val" != "$exp_val" ]; then
      echo "  [MISMATCH] $key: got='$got_val' expected='$exp_val'"
      mismatches=1
    fi
  done < <(echo "$expected_json" | jq -r '.expected? // {} | keys[]')

  # Verify missing keys
  while IFS= read -r key; do
    got_val="$(echo "$json" | jq -r --arg k "$key" '.[$k] // empty')"
    if [ -n "$got_val" ]; then
      echo "  [MISMATCH] $key: should not exist but got='$got_val'"
      mismatches=1
    fi
  done < <(echo "$expected_json" | jq -r '.missing[]? // empty')

  if [ "$mismatches" -eq 0 ]; then
    echo "  [OK]"
    ((++pass))
  else
    mise doctor
    echo "  [FAIL]"
    ((++fail))
  fi

  popd >/dev/null
done

echo
echo "Summary: pass=$pass fail=$fail"
[ "$fail" -eq 0 ] || exit 1
