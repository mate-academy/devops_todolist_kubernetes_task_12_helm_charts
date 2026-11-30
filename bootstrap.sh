#!/bin/bash

# 1. Create kind cluster
kind create cluster --config cluster.yml
kubectl wait --for=condition=Ready nodes --all --timeout=180s

# 2. Inspect node labels and taints, then taint nodes labeled app=mysql
kubectl get nodes --show-labels
kubectl describe nodes | grep -E "^Name:|Taints:"
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite

# 3. Install Ingress Controller and wait until it is ready
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=180s

# 4. Deploy the helm chart
helm install todoapp ./.infrastructure/helm-chart/todoapp
