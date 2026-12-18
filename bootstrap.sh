#!/bin/bash
set -e

CLUSTER_NAME="kind"
CHART_PATH="./.infrastructure/helm-chart/todoapp"

# 1. Create kind cluster (skip if it already exists)
if ! kind get clusters | grep -qx "${CLUSTER_NAME}"; then
  kind create cluster --name "${CLUSTER_NAME}" --config cluster.yml
fi

# 2. Inspect nodes for labels and taints, then taint nodes labeled with app=mysql
kubectl get nodes --show-labels
kubectl describe nodes | grep -E "^Name:|^Taints:"
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite

# 3. Install Ingress Controller and wait until it is ready
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
# Pin the controller to the control-plane node (ingress-ready=true), where ports 80/443 are mapped in cluster.yml
kubectl patch deployment ingress-nginx-controller -n ingress-nginx --type merge \
  -p '{"spec":{"template":{"spec":{"nodeSelector":{"ingress-ready":"true","kubernetes.io/os":"linux"}}}}}'
kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=180s
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s

# 4. Deploy todoapp helm chart (includes mysql sub-chart and Ingress)
helm upgrade --install todoapp "${CHART_PATH}"
