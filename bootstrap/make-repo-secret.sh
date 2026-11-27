#!/usr/bin/env bash
# bootstrap/make-repo-secret.sh <lume-bot's App id> <installation id> <lume-bot's private key file>
set -euo pipefail

app_id=${1:?usage: bootstrap/make-repo-secret.sh <app id> <installation id> <private key file>}
installation_id=${2:?usage: bootstrap/make-repo-secret.sh <app id> <installation id> <private key file>}
private_key=${3:?usage: bootstrap/make-repo-secret.sh <app id> <installation id> <private key file>}
cd "$(git rev-parse --show-toplevel)"

out=environments/production/argo-cd/secrets.sops.yaml
kubectl create secret generic lume-infra-repo --namespace argocd \
  --from-literal=type=git \
  --from-literal=url=https://github.com/cantilevr/lume-infra \
  --from-literal=githubAppID="$app_id" \
  --from-literal=githubAppInstallationID="$installation_id" \
  --from-file=githubAppPrivateKey="$private_key" \
  --dry-run=client -o yaml \
  | yq '.metadata.labels."argocd.argoproj.io/secret-type" = "repository" | del(.metadata.creationTimestamp)' \
  | sops --encrypt --filename-override "$out" --input-type yaml --output-type yaml /dev/stdin > "$out"
echo "Wrote $out"
