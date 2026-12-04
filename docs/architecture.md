# Architecture

## Components

```mermaid
flowchart TB
  subgraph Azure
    ACR[ACR]
    SQ[(Storage Queue 'jobs')]
    subgraph AKS
      subgraph sys[system pool - 2x D2s_v5]
        KEDAop[KEDA operator]
        NAPc[NAP controller]
      end
      subgraph crit[NodePool: on-demand-critical]
        PROM[Prometheus]
        GRAF[Grafana]
        OC[OpenCost]
      end
      subgraph spot[NodePool: spot-general]
        API[api]
        WRK[worker]
      end
    end
  end
  ACR --> AKS
  API --> SQ
  WRK --> SQ
  KEDAop -- Workload Identity --> SQ
  KEDAop -- PromQL --> PROM
  PROM -- scrape --> API
  OC --> PROM --> GRAF
```

## Scale-up sequence (queue flood)

```mermaid
sequenceDiagram
  participant K6 as k6
  participant API as api
  participant Q as Storage Queue
  participant KEDA as KEDA
  participant K8s as Scheduler
  participant NAP as NAP/Karpenter
  participant W as worker
  K6->>API: POST /jobs (x500)
  API->>Q: send_message
  KEDA->>Q: poll queue length (10s)
  KEDA->>K8s: scale worker 0 -> N
  K8s-->>NAP: pods Pending (no capacity)
  NAP->>NAP: pick cheapest Spot SKU (amd64/arm64)
  NAP-->>K8s: new node Ready
  K8s->>W: schedule workers
  W->>Q: receive + delete
  Note over KEDA,NAP: queue empty -> KEDA scales to 0 (60s cooldown)<br/>NAP consolidates empty nodes (30s)
```

## Identity

- `app` identity: `Storage Queue Data Contributor`, federated to `spotwise/spotwise-app`.
- `keda` identity: `Storage Queue Data Reader`, federated to `kube-system/keda-operator`.
- No storage keys or connection strings anywhere.

## Node placement

Workloads choose a pool with `nodeSelector: workload-tier`. `critical` = on-demand (monitoring), `spot` = Spot (demo app). The system pool is tainted `CriticalAddonsOnly`.
