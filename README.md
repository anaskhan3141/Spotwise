# SpotWise: Cost-Optimized Autoscaling on AKS

Event-driven pod scaling (KEDA) on top of just-in-time, Spot-first node provisioning (AKS Node Auto-Provisioning), with per-namespace cost visibility (OpenCost). The repo includes a repeatable benchmark against a static node pool.

## The problem

Clusters on fixed node pools tend to run at low utilization while paying on-demand rates for every node. CPU/memory-based HPA also reacts late to real demand and cannot scale to zero.

## The approach

| Layer | Tool | Role |
|---|---|---|
| Pods | **KEDA** | Worker: 0 to 20 pods on queue depth. API: 1 to 10 pods on request rate. |
| Nodes | **AKS NAP** (managed Karpenter) | Creates right-sized nodes when pods are pending, Spot-first, removes empty or underused nodes after 30s. |
| Cost | **OpenCost + Grafana** | Cost per namespace and workload. |
| Infra | **Terraform** | VNet, AKS, ACR, Storage Queue, Workload Identity. |

## Architecture

```mermaid
flowchart LR
  k6[k6 load test] -->|HTTP| LB[Azure LB]
  LB --> API[api pods]
  API -->|enqueue| Q[(Storage Queue)]
  Q -->|dequeue| W[worker pods]

  Q -. queue depth .-> KEDA
  P[Prometheus] -. req/s .-> KEDA
  API -. /metrics .-> P
  KEDA -->|scale 0..N| W
  KEDA -->|scale 1..N| API

  W & API -. pending pods .-> NAP[NAP / Karpenter]
  NAP -->|Spot VMs: amd64 + arm64| SPOT[spot-general nodes]
  NAP -->|on-demand VMs| CRIT[on-demand-critical nodes]
  CRIT --- P
  CRIT --- OC[OpenCost] --> G[Grafana]
```

More detail in [docs/architecture.md](docs/architecture.md). Why each tool was chosen: [docs/decisions.md](docs/decisions.md).

## Repo layout

```
terraform/      AKS (NAP + KEDA add-on), VNet, ACR, Storage Queue, Workload Identity
k8s/nap/        NodePools + AKSNodeClass
k8s/keda/       TriggerAuthentication + ScaledObjects
k8s/app/        api + worker manifests (kustomize)
k8s/baseline/   static-pool variant used for the benchmark
k8s/monitoring/ kube-prometheus-stack values
k8s/opencost/   OpenCost values
app/            demo api (FastAPI) and queue worker
loadtest/       k6 scripts
scripts/        sample.sh, CSV sampler for benchmark runs
docs/           architecture, decisions, benchmark
```

## Prerequisites

Azure CLI, Terraform 1.6+, kubectl, Helm, Docker with buildx, k6, `envsubst` (gettext), and an Azure subscription with Spot vCPU quota in your region.

## Quickstart

```bash
az login
cp terraform/terraform.tfvars.example terraform/terraform.tfvars   # set subscription_id
make up           # infrastructure, about 10 minutes
make creds        # kubeconfig
make nap          # NodePools
make monitoring   # Prometheus, Grafana, OpenCost
make images       # multi-arch images to ACR
make app          # api + worker
make keda         # scalers
make test         # prints the k6 commands
make destroy      # tear everything down when finished
```

Grafana: `kubectl -n monitoring port-forward svc/kps-grafana 3000:80`. User is `admin`; the password is in the chart secret:

```bash
kubectl -n monitoring get secret kps-grafana -o jsonpath="{.data.admin-password}" | base64 -d
```

OpenCost UI: `kubectl -n opencost port-forward svc/opencost 9090:9090`.

**Cost warning:** this creates billable Azure resources. Run `make destroy` after every session.

## Results

See [docs/BENCHMARK.md](docs/BENCHMARK.md) for the method and the results table. Figures are measured from the demo load profile, not extrapolated production claims.

## Limitations

- Single cluster, no GitOps or CI.
- Spot eviction handling relies on NAP defaults and queue re-delivery. Azure gives about 30 seconds of notice.
- NAP and the AKS KEDA add-on change quickly; check the current Azure docs if a setting is rejected.
- Demo setup only: Grafana and OpenCost are reached by port-forward, not exposed publicly.

## Future work

GitOps with Argo CD, Spot eviction drills, Service Bus instead of Storage Queue, the KEDA HTTP add-on, cost alerts on OpenCost metrics.

## License

MIT, see [LICENSE](LICENSE).
