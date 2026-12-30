#!/bin/bash
# Create kind cluster
kind create cluster --config cluster.yml

# Inspect node labels and taints
kubectl get nodes --show-labels
kubectl get nodes -o custom-columns=NAME:.metadata.name,TAINTS:.spec.taints
# Taint nodes for MySQL
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
# Wait for Ingress Controller
kubectl patch deployment ingress-nginx-controller -n ingress-nginx -p '{"spec":{"template":{"spec":{"nodeSelector":{"ingress-ready":"true"}}}}}'
kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=300s

# Deploy todoapp with mysql
helm upgrade --install todoapp .infrastructure/helm-chart/todoapp
