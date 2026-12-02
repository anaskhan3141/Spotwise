#!/usr/bin/env bash
# Samples cluster state every INTERVAL seconds into a CSV for the benchmark.
# Columns: timestamp, total_nodes, spot_nodes, ondemand_nodes, arm64_nodes, api_pods, worker_pods
# Usage: scripts/sample.sh results.csv [interval_seconds]
set -euo pipefail

OUT="${1:?usage: sample.sh <out.csv> [interval]}"
INTERVAL="${2:-10}"

echo "timestamp,total_nodes,spot_nodes,ondemand_nodes,arm64_nodes,api_pods,worker_pods" > "$OUT"

while true; do
  nodes=$(kubectl get nodes -L karpenter.sh/capacity-type -L kubernetes.io/arch --no-headers)
  total=$(echo "$nodes" | grep -c . || true)
  spot=$(echo "$nodes" | grep -c ' spot ' || true)
  ondemand=$(echo "$nodes" | grep -c ' on-demand ' || true)
  arm=$(echo "$nodes" | grep -c ' arm64' || true)
  api=$(kubectl -n spotwise get pods -l app=api --field-selector=status.phase=Running --no-headers 2>/dev/null | grep -c . || true)
  wrk=$(kubectl -n spotwise get pods -l app=worker --field-selector=status.phase=Running --no-headers 2>/dev/null | grep -c . || true)
  echo "$(date -u +%FT%TZ),$total,$spot,$ondemand,$arm,$api,$wrk" | tee -a "$OUT"
  sleep "$INTERVAL"
done
