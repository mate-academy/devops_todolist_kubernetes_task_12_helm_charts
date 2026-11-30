#!/bin/bash

# 1. Create kind cluster
kind create cluster --config cluster.yml
kubectl wait --for=condition=Ready nodes --all --timeout=180s

# 2. Taint nodes labeled app=mysql
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite

# 3. Install Ingress Controller
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

# 4. Deploy the helm chart
helm install todoapp ./helm-chart/todoapp
