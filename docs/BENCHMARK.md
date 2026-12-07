# Benchmark: Static Node Pool vs. SpotWise

> Status: **template, not yet measured.** Fill in after running both scenarios.

## Method

Same app images, same k6 scripts, same region, same duration.

| | Baseline | SpotWise |
|---|---|---|
| Nodes | 3x Standard_D4s_v5 on-demand, always on (`baseline_node_count=3`) | NAP: Spot, amd64 + arm64, on demand |
| Pods | api=6, worker=20 fixed | KEDA: api 1-10, worker 0-20 |
| Deploy | `make baseline` | `make app && make keda` |

Run order (per scenario):

1. `scripts/sample.sh results-<scenario>.csv 10` in a second terminal.
2. `k6 run -e BASE_URL=http://<ip> loadtest/queue-flood.js`
3. `k6 run -e BASE_URL=http://<ip> loadtest/api-load.js` (~15 min)
4. Keep sampling ~10 min after load ends to capture scale-in.

## Metrics

- **Node-hours** by type (from the CSV: sum of nodes x interval).
- **Cost** = node-hours x hourly price per SKU (Azure retail prices; record SKU, region, and date). Cross-check against OpenCost.
- **Scale-up latency**: time from queue flood start to first worker Running; time from load start to extra API pod Ready.
- **Scale-in time**: time from load end to node count returning to idle level.
- **Job completion**: time to drain 500 jobs.
- **API p95 latency / error rate** from k6 (to show savings did not cost reliability).

## Results

| Metric | Baseline | SpotWise |
|---|---|---|
| Peak nodes | | |
| Average nodes | | |
| Node-hours | | |
| Hourly cost at peak | | |
| Total cost for run | | |
| Worker scale-up latency (flood to first Running) | n/a | |
| Drain time for 500 jobs | | |
| API p95 latency | | |
| API error rate | | |
| Time to scale in after load | n/a | |

**Savings:** (baseline cost - SpotWise cost) / baseline cost = `__%` for this load profile.

## Evidence

Add screenshots to `docs/img/`: node count over time, KEDA replica count, Grafana cost per namespace, OpenCost allocation view.

## Caveats

- Spot prices and availability vary by region and time; record the date.
- A short demo run does not represent steady production traffic.
- Any monthly projection must be labeled as an extrapolation with assumptions stated.
