# Design Decisions

## ADR-1: NAP instead of self-hosted Karpenter
NAP is the Azure-managed, Karpenter-based provisioner (`karpenter.sh/v1` NodePool + `karpenter.azure.com` AKSNodeClass). Less to operate than the self-hosted Azure provider. Trade-off: fewer knobs and a managed upgrade cadence.

**NAP enablement:** Terraform sets `node_provisioning_profile { mode = "Auto" }`. If your azurerm version doesn't support it, run `az aks update -g <rg> -n <aks> --node-provisioning-mode Auto`. NAP requires Azure CNI Overlay + Cilium.

**Default NodePools:** NAP ships a default NodePool that can also take your workloads. For clean benchmarks, disable it (`az aks update ... --node-provisioning-default-pools None`, check current flag name) so only `on-demand-critical` and `spot-general` exist.

## ADR-2: Two NodePools, not three
Critical (on-demand) vs. general (Spot) is enough to show the cost model. CI burst pools and multi-tier setups add complexity without new concepts.

## ADR-3: KEDA for pod scaling
CPU-based HPA lags and cannot scale to zero. KEDA scales on the real demand signal: queue depth (worker) and request rate (api). Uses the managed AKS KEDA add-on.

## ADR-4: Storage Queue, not Service Bus
Cheapest, simplest, supported by KEDA's `azure-queue` scaler with Workload Identity. Service Bus is listed as future work.

## ADR-5: Spot with queue re-delivery
Azure gives ~30s eviction notice (AWS: 2 min). The worker uses a 30s visibility timeout so interrupted jobs are re-delivered; jobs are idempotent and short. The API runs on Spot too, with a 25s grace period and >=1 replica; acceptable for a demo, not for strict production SLOs.

## ADR-6: Mixed amd64 + arm64
Arm64 (Ampere Dpsv6) is often cheaper per vCPU. Images are built multi-arch with buildx, and the Spot pool allows both architectures so NAP picks the cheapest available.

## ADR-7: Workload Identity everywhere
No storage keys. Separate identities for the app (read/write) and KEDA (read-only).

## ADR-8: Honest benchmarking
Savings are computed from measured node-hours x Azure retail price for the same load profile, not from extrapolated monthly figures. See BENCHMARK.md.
