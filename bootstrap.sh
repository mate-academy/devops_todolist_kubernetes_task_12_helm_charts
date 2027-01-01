#!/bin/bash

set -e

echo "Creating Kind cluster..."
kind create cluster --config cluster.yml --name todoapp-cluster

echo "Inspecting node labels and taints..."
kubectl get nodes --show-labels
kubectl describe nodes | grep -A3 Taints

echo "Labeling worker nodes..."
kubectl label node todoapp-cluster-worker app=mysql --overwrite
kubectl label node todoapp-cluster-worker2 app=mysql --overwrite
kubectl label node todoapp-cluster-worker3 app=mysql --overwrite
kubectl label node todoapp-cluster-worker4 app=todoapp --overwrite
kubectl label node todoapp-cluster-worker5 app=todoapp --overwrite
kubectl label node todoapp-cluster-worker6 app=todoapp --overwrite

echo "Tainting mysql nodes..."
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite

echo "Installing ingress-nginx controller..."
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

echo "Waiting for ingress-nginx to be ready..."
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s

echo "Updating Helm dependencies..."
helm dependency update helm-chart/todoapp

echo "Installing todoapp Helm chart..."
helm upgrade --install todoapp helm-chart/todoapp --namespace mateapp --create-namespace

echo "Waiting for deployment..."
kubectl wait --for=condition=Available deployment/todoapp-deployment -n mateapp --timeout=180s

echo "Writing cluster resources to output.log..."
kubectl get all,cm,secret,ing -A > output.log

echo "Deployment complete. Resources saved to output.log."
