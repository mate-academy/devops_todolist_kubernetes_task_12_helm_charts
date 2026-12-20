#!/bin/bash

set -euo pipefail

# Execute from repository root
cd "$(dirname "$0")"

CLUSTER_NAME="todoapp"

echo "=== Creating kind cluster ==="

# Create the cluster only if it does not already exist
if ! kind get clusters | grep -qx "$CLUSTER_NAME"; then
    kind create cluster --name "$CLUSTER_NAME" --config cluster.yml
else
    echo "Cluster '$CLUSTER_NAME' already exists."
fi

echo "=== Waiting for cluster nodes ==="

kubectl wait --for=condition=Ready nodes --all --timeout=180s

echo "=== Inspecting MySQL nodes ==="

kubectl get nodes -l app=mysql --show-labels

echo "=== Tainting MySQL nodes ==="

MYSQL_NODES=$(kubectl get nodes -l app=mysql -o name)

if [[ -z "$MYSQL_NODES" ]]; then
    echo "ERROR: No nodes found with label app=mysql."
    exit 1
fi

while IFS= read -r node; do
    [[ -z "$node" ]] && continue
    kubectl taint "$node" app=mysql:NoSchedule --overwrite
done <<< "$MYSQL_NODES"

echo "=== Verifying MySQL node taints ==="

kubectl describe nodes -l app=mysql

echo "=== Deploying prerequisites ==="

kubectl apply -f .infrastructure/mysql/ns.yml
kubectl apply -f .infrastructure/app/ns.yml

echo "=== Installing Ingress Controller ==="

kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

echo "=== Waiting for Ingress Controller ==="

kubectl rollout status deployment/ingress-nginx-controller 
    -n ingress-nginx --timeout=300s

echo "=== Locating TodoApp Helm chart ==="

# Support the chart directory names used in the project.
if [[ -f "./helm-charts/todoapp/Chart.yaml" ]]; then
    CHART_DIR="./helm-charts/todoapp"
elif [[ -f "./helm-chart/todoapp/Chart.yaml" ]]; then
    CHART_DIR="./helm-chart/todoapp"
else
    echo "ERROR: Cannot find TodoApp Helm chart."
    echo "Expected ./helm-chart/todoapp/Chart.yaml or ./helm-charts/todoapp/Chart.yaml"
    exit 1
fi

echo "Using Helm chart: $CHART_DIR"

echo "=== Installing TodoApp Helm chart ==="

helm upgrade --install todoapp "$CHART_DIR" 
    --namespace todoapp 
    --create-namespace

echo "=== Waiting for TodoApp deployment ==="

kubectl rollout status deployment/todoapp 
    -n todoapp --timeout=300s

echo "=== Collecting Kubernetes resources ==="

kubectl get all,cm,secret,ing -A > output.log

echo "=== Deployment completed successfully ==="
echo "Cluster resources saved to output.log"