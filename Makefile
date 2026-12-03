SHELL := /bin/bash
TF    := terraform -chdir=terraform

# Resolved lazily from Terraform outputs (only works after `make up`).
tfo = $(shell $(TF) output -raw $(1) 2>/dev/null)

RG          = $(call tfo,resource_group)
AKS         = $(call tfo,aks_name)
ACR         = $(call tfo,acr_name)
export ACR_LOGIN_SERVER      = $(call tfo,acr_login_server)
export STORAGE_ACCOUNT       = $(call tfo,storage_account)
export APP_IDENTITY_CLIENT_ID  = $(call tfo,app_identity_client_id)
export KEDA_IDENTITY_CLIENT_ID = $(call tfo,keda_identity_client_id)

VARS = '$$ACR_LOGIN_SERVER $$STORAGE_ACCOUNT $$APP_IDENTITY_CLIENT_ID $$KEDA_IDENTITY_CLIENT_ID'

.PHONY: help up creds nap images monitoring app keda test baseline baseline-down destroy

help:
	@echo "make up          terraform: AKS + NAP + KEDA add-on + ACR + queue + identities"
	@echo "make creds       fetch kubeconfig"
	@echo "make nap         apply NodePools (on-demand-critical, spot-general)"
	@echo "make images      build + push multi-arch api/worker images to ACR"
	@echo "make monitoring  install Prometheus/Grafana + OpenCost"
	@echo "make app         deploy api + worker"
	@echo "make keda        apply KEDA TriggerAuthentication + ScaledObjects"
	@echo "make test        print k6 commands (needs API external IP)"
	@echo "make baseline    deploy static baseline (set baseline_node_count=3 first)"
	@echo "make destroy     tear everything down"

up:
	$(TF) init
	$(TF) apply

creds:
	az aks get-credentials -g $(RG) -n $(AKS) --overwrite-existing

nap:
	kubectl apply -f k8s/nap/

images:
	az acr login -n $(ACR)
	docker buildx build --platform linux/amd64,linux/arm64 -t $(ACR_LOGIN_SERVER)/spotwise-api:latest --push app/api
	docker buildx build --platform linux/amd64,linux/arm64 -t $(ACR_LOGIN_SERVER)/spotwise-worker:latest --push app/worker

monitoring:
	helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
	helm repo add opencost https://opencost.github.io/opencost-helm-chart
	helm repo update
	helm upgrade --install kps prometheus-community/kube-prometheus-stack \
	  -n monitoring --create-namespace -f k8s/monitoring/values.yaml
	helm upgrade --install opencost opencost/opencost \
	  -n opencost --create-namespace -f k8s/opencost/values.yaml

app:
	kubectl kustomize k8s/app | envsubst $(VARS) | kubectl apply -f -

keda:
	for f in k8s/keda/*.yaml; do envsubst $(VARS) < $$f | kubectl apply -f -; done

test:
	@IP=$$(kubectl -n spotwise get svc api -o jsonpath='{.status.loadBalancer.ingress[0].ip}'); \
	echo "API: http://$$IP"; \
	echo "k6 run -e BASE_URL=http://$$IP loadtest/queue-flood.js"; \
	echo "k6 run -e BASE_URL=http://$$IP loadtest/api-load.js"; \
	echo "scripts/sample.sh results.csv   # in another terminal"

baseline:
	kubectl kustomize k8s/baseline | envsubst $(VARS) | kubectl apply -f -

baseline-down:
	kubectl delete -k k8s/app --ignore-not-found

destroy:
	-kubectl delete -f k8s/keda/ --ignore-not-found
	-kubectl delete ns spotwise --ignore-not-found
	-kubectl delete nodepool --all
	$(TF) destroy
