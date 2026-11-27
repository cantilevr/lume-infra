#!/usr/bin/env bash
set -uo pipefail

cd "$(git rev-parse --show-toplevel)"
dir=scripts/testdata/check-sops
failed=0

expect() {
  local want=$1 file=$2
  if scripts/check-sops.sh "$file" >/dev/null 2>&1; then got=pass; else got=fail; fi
  if [ "$got" = "$want" ]; then echo "ok: $file: $want"; else echo "FAIL: $file: want $want, got $got" >&2; failed=1; fi
}

expect pass "$dir/encrypted.yaml"
expect fail "$dir/no-metadata.yaml"
expect fail "$dir/plain-value.yaml"
expect fail "$dir/plain-number.yaml"
expect fail "$dir/plain-in-list.yaml"
exit "$failed"
