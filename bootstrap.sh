#!/bin/bash
kind create cluster --config cluster.yml

kubectl get nodes --show-labels
kubectl describe nodes | grep -E "Taints|Labels"

kubectl taint nodes -l app=mysql app=mysql:NoSchedule

kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=90s

helm install todoapp .infrastructure/helm-chart/todoapp
