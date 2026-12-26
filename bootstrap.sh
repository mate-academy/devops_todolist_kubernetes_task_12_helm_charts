#!/bin/bash
set -e

# 1. Cluster (nodes and their labels come from cluster.yml)
if ! kind get clusters | grep -q '^todoapp$'; then
  kind create cluster --name todoapp --config ./cluster.yml
fi
kubectl config use-context kind-todoapp

# 2. Inspect the nodes: labels and taints
kubectl get nodes --show-labels
kubectl describe nodes | grep -E "^Name:|^Taints:"

# 3. Taint the nodes labeled app=mysql
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite

# 4. Install Ingress Controller
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.2/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=180s

# 5. Deploy the todoapp Helm chart (the mysql sub-chart is installed with it)
helm upgrade --install todoapp ./.infrastructure/helm-chart/todoapp
kubectl rollout status statefulset/mysql-statefulset -n mysql-ns --timeout=600s
kubectl rollout status deployment/todoapp-deployment -n todoapp-ns --timeout=600s
