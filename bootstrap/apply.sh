#!/usr/bin/env bash
# One-time steps 5: bootstrap/apply.sh <your copy of the age private key>
set -euo pipefail

key=${1:?usage: bootstrap/apply.sh <age key file>}
cd "$(git rev-parse --show-toplevel)"

chart=$(yq .argoCd.chart apps/values.yaml)
repo=$(yq .argoCd.repoURL apps/values.yaml)
version=$(yq .argoCd.version apps/values.yaml)

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -

kubectl -n argocd create secret generic sops-age --from-file=keys.txt="$key" \
  --dry-run=client -o yaml | kubectl apply -f -

helm template argocd "$chart" --repo "$repo" --version "$version" --namespace argocd \
  -f environments/production/argo-cd/values.yaml \
  | kubectl apply --server-side -n argocd -f -

SOPS_AGE_KEY_FILE="$key" sops -d environments/production/argo-cd/secrets.sops.yaml \
  | kubectl apply -f -

kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=5m
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=5m

helm template lume-root apps --namespace argocd | kubectl apply -f -
