#!/bin/bash

set -euo pipefail

# Execute from repository root
cd "$(dirname "$0")"

echo "=== Deploying prerequisites ==="

# Create namespaces
kubectl apply -f .infrastructure/mysql/ns.yml
kubectl apply -f .infrastructure/app/ns.yml

# Install Ingress Controller for kind
echo "=== Installing Ingress Controller ==="

kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

echo "=== Installing TodoApp Helm chart ==="

helm upgrade --install todoapp ./helm-chart/todoapp/

echo "=== Waiting for Ingress Controller ==="

kubectl rollout status deployment/ingress-nginx-controller \
    -n ingress-nginx --timeout=300s

echo "=== Collecting Kubernetes resources ==="

kubectl get all,cm,secret,ing -A > output.log

echo "=== Deployment completed successfully ==="
echo "Cluster resources saved to output.log"
