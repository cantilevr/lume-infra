#!/usr/bin/env bash
# Every secrets.sops.yaml must be SOPS-encrypted: in each of its documents, SOPS metadata and no plain
# value outside it.
# With no arguments it checks every secrets.sops.yaml in the repo; otherwise, the files given.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
if [ $# -gt 0 ]; then
  files=("$@")
else
  files=()
  while IFS= read -r f; do files+=("$f"); done < <(git ls-files --cached --others --exclude-standard -- '*secrets.sops.yaml')
fi

failed=0
for f in ${files[@]+"${files[@]}"}; do
  documents=$(yq -N 'document_index' "$f" | sort -un)
  for i in $documents; do
    doc="select(document_index == $i)"
    if [ "$(yq "$doc | .sops.mac | tag" "$f")" != '!!str' ]; then
      echo "$f, document $i: no SOPS metadata" >&2
      failed=1
      continue
    fi
    plain=$(yq "$doc | [del(.sops) | .. | select(tag != \"!!map\" and tag != \"!!seq\") | select(tag != \"!!str\" or test(\"^ENC\\[\") | not) | path | join(\".\")] | .[]" "$f")
    if [ -n "$plain" ]; then
      echo "$f, document $i: plain values at:" >&2
      printf '  %s\n' $plain >&2
      failed=1
    fi
  done
done

[ "$failed" = 0 ] && echo "SOPS check: ${#files[@]} file(s) encrypted"
exit "$failed"
