#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHART_DIR="$ROOT_DIR/helm-chart/todoapp"

echo "Checking Kind cluster..."
if ! kind get clusters | grep -qx "todoapp"; then
    kind create cluster --name todoapp --config "$ROOT_DIR/cluster.yml"
fi

echo "Inspecting nodes..."
kubectl get nodes --show-labels
kubectl describe nodes

echo "Applying MySQL node taints..."
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite

echo "Installing ingress-nginx..."
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

echo "Waiting for ingress controller..."
kubectl rollout status deployment/ingress-nginx-controller \
    --namespace ingress-nginx \
    --timeout=180s

echo "Building Helm dependencies..."
helm dependency build "$CHART_DIR"

echo "Installing TodoApp and MySQL..."
helm upgrade --install todoapp "$CHART_DIR"

echo "Applying Ingress..."
kubectl apply -f "$ROOT_DIR/.infrastructure/ingress/ingress.yml"

echo "Deployment completed."