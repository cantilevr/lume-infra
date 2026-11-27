#!/usr/bin/env bash
# Every secrets.sops.yaml must be SOPS-encrypted: SOPS metadata, and no plain value outside it.
# With no arguments it checks every secrets.sops.yaml in the repo; otherwise, the files given.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
if [ $# -gt 0 ]; then
  files=("$@")
else
  files=()
  while IFS= read -r f; do files+=("$f"); done < <(git ls-files --cached --others --exclude-standard -- '*secrets.sops.yaml' ':!scripts/testdata/**')
fi

failed=0
for f in ${files[@]+"${files[@]}"}; do
  if [ "$(yq '.sops.mac | tag' "$f")" != '!!str' ]; then
    echo "$f: no SOPS metadata" >&2
    failed=1
    continue
  fi
  plain=$(yq '[del(.sops) | .. | select(tag != "!!map" and tag != "!!seq") | select(tag != "!!str" or test("^ENC\[") | not) | path | join(".")] | .[]' "$f")
  if [ -n "$plain" ]; then
    echo "$f: plain values at:" >&2
    printf '  %s\n' $plain >&2
    failed=1
  fi
done

[ "$failed" = 0 ] && echo "SOPS check: ${#files[@]} file(s) encrypted"
exit "$failed"
