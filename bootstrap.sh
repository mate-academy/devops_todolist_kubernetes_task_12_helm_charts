#!/bin/bash

set -Eeuo pipefail

kind create cluster --config cluster.yml --name cluster

kubectl get nodes --show-labels
kubectl describe nodes | grep -E "^Name:|Taints:"

kubectl taint nodes -l app=mysql app=mysql:NoSchedule

taints=$(kubectl get nodes -l app=mysql -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.taints[?(@.key=="app")].effect}{"\n"}{end}')


if ! echo "$taints" | grep NoSchedule >/dev/null; then
  echo "Error: nodes with label app=mysql do not have taint app=mysql:NoSchedule" >&2
  exit 1
fi



kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=180s

kubectl wait --namespace ingress-nginx \
  --for=condition=Ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s


helm install todoapp-release ./.infrastructure/helm-chart/todoapp --wait --timeout 5m


kubectl get all,cm,secret,ing -A > output.log