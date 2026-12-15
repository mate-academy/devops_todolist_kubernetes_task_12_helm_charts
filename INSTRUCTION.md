# Deployment Instructions

## Prerequisites

- [kind](https://kind.sigs.k8s.io/) installed
- [kubectl](https://kubernetes.io/docs/tasks/tools/) installed
- [helm](https://helm.sh/docs/intro/install/) installed
- Docker running

## Deploy to Kubernetes

Run the bootstrap script:
```bash
bash bootstrap.sh
```

Or manually step by step:
```bash
kind create cluster --config cluster.yml

kubectl taint nodes -l app=mysql app=mysql:NoSchedule

kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=90s

helm dependency update helm-chart/todoapp

helm install todoapp helm-chart/todoapp
```

## Validate Deployment

Check all pods are running:
```bash
kubectl get pods -n todoapp
kubectl get pods -n mysql
```

Expected: all pods in `Running` status.

Check MySQL StatefulSet:
```bash
kubectl get statefulset -n mysql
```

Expected: `mysql` StatefulSet with 2/2 ready replicas.

Check HPA:
```bash
kubectl get hpa -n todoapp
```

Expected: `todoapp` HPA with min 2, max 5 replicas.

Check Ingress:
```bash
kubectl get ingress -n todoapp
```

Expected: `todoapp-ingress` with class `nginx`.

## Validate App is Running

Open in browser: http://localhost

Expected: ToDo app is running, no errors.
