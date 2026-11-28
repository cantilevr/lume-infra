#!/usr/bin/env bash
# bootstrap/make-api-secrets.sh <GitHub user for the pull token>
# Reads RESEND_API_KEY, LUME_API_KEY and GHCR_TOKEN (read:packages) from the environment; stores the
# admin key only as its SHA-256.
set -euo pipefail

user=${1:?usage: bootstrap/make-api-secrets.sh <GitHub user for the pull token>}
: "${RESEND_API_KEY:?set RESEND_API_KEY}" "${LUME_API_KEY:?set LUME_API_KEY}" "${GHCR_TOKEN:?set GHCR_TOKEN}"
cd "$(git rev-parse --show-toplevel)"

out=environments/production/lume-api/secrets.sops.yaml
tmp=$(mktemp "$out.XXXXXX")
trap 'rm -f "$tmp"' EXIT
hash=$(printf '%s' "$LUME_API_KEY" | shasum -a 256 | cut -d' ' -f1)
{
  kubectl create secret generic lume-api-sops --namespace lume \
    --from-literal=LUME_EMAIL_RESENDAPIKEY="$RESEND_API_KEY" \
    --from-literal=LUME_ADMIN_APIKEYHASH="$hash" \
    --dry-run=client -o yaml
  echo '---'
  kubectl create secret docker-registry ghcr-pull --namespace lume \
    --docker-server=ghcr.io --docker-username="$user" --docker-password="$GHCR_TOKEN" \
    --dry-run=client -o yaml
} | yq 'del(.metadata.creationTimestamp)' \
  | sops --encrypt --filename-override "$out" --input-type yaml --output-type yaml /dev/stdin > "$tmp"
mv "$tmp" "$out"
echo "Wrote $out"
