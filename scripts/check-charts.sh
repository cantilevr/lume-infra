#!/usr/bin/env bash
# scripts/check-charts.sh: lints and renders apps/ and every chart with production's values.
# Prints apps/ rendered, and what failed on stderr. Fetches the upstream charts.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
production=environments/production
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

names=()
pids=()
check() {
  local name=$1
  shift
  "$@" > "$logs/${#names[@]}" 2>&1 &
  names+=("$name")
  pids+=($!)
}

upstream() {
  local release=$1 key=$2 namespace=$3 folder=$4
  check "render $folder" helm template "$release" "$(yq ".$key.chart" apps/values.yaml)" \
    --repo "$(yq ".$key.repoURL" apps/values.yaml)" \
    --version "$(yq ".$key.version" apps/values.yaml)" \
    --namespace "$namespace" \
    -f "$production/$folder/values.yaml"
}

check "render apps" helm template lume-root apps --namespace argocd
check "lint apps" helm lint apps
upstream argocd argoCd argocd argo-cd
upstream cnpg cloudnativePg cnpg-system cloudnative-pg
upstream cert-manager certManager cert-manager cert-manager
upstream plugin-barman-cloud barmanCloud cnpg-system plugin-barman-cloud
upstream k8s-monitoring k8sMonitoring monitoring k8s-monitoring
for chart in charts/*/; do
  name=$(basename "$chart")
  check "lint $name" helm lint "$chart" -f "$production/$name/values.yaml"
  check "render $name" helm template "$name" "$chart" -f "$production/$name/values.yaml"
done

failed=0
for i in "${!pids[@]}"; do
  if ! wait "${pids[$i]}"; then
    echo "Charts check: ${names[$i]} failed" >&2
    cat "$logs/$i" >&2
    failed=1
  fi
done

if [ "$failed" = 0 ]; then
  cat "$logs/0"
  echo "Charts check: ${#names[@]} checks passed"
fi
exit "$failed"
