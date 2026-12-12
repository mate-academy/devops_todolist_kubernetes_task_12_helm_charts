#!/bin/bash
#kubectl apply -f .infrastructure/mysql/ns.yml
#kubectl apply -f .infrastructure/mysql/configMap.yml
#kubectl apply -f .infrastructure/mysql/secret.yml
#kubectl apply -f .infrastructure/mysql/service.yml
#kubectl apply -f .infrastructure/mysql/statefulSet.yml

#kubectl apply -f .infrastructure/app/ns.yml
#kubectl apply -f .infrastructure/app/pv.yml
#kubectl apply -f .infrastructure/app/pvc.yml
#kubectl apply -f .infrastructure/app/secret.yml
#kubectl apply -f .infrastructure/app/configMap.yml
#kubectl apply -f .infrastructure/app/clusterIp.yml
#kubectl apply -f .infrastructure/app/nodeport.yml
#kubectl apply -f .infrastructure/app/hpa.yml
#kubectl apply -f .infrastructure/app/deployment.yml

#Create Kubernetes cluster
kind create cluster --name helm --config cluster.yml
# Select cluster
kubectl config use-context kind-helm
# Inspect nodes
kubectl get nodes --show-labels
#Inspect node taints
kubectl get nodes -o custom-columns='NAME:.metadata.name,TAINTS:.spec.taints'
# Taint MySQL nodes
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite
#Install Ingress Controller
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
#Install Metrics Server
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.7.2/components.yaml
#Configure Metrics Server for kind
kubectl patch deployment metrics-server -n kube-system --type=json \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
#Wait for Ingress Controller
kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx
kubectl wait --for=condition=complete job/ingress-nginx-admission-patch -n ingress-nginx --timeout=300s
#Deploy Helm Chart
helm upgrade --install dev .infrastructure/helm-chart/todoapp