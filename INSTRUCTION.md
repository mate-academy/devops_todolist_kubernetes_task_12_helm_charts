# Instructions

## Prerequisites

- Docker
- Kind
- kubectl
- Helm

## Deploy

Create the Kind cluster:

```bash
kind create cluster --name todoapp --config cluster.yml
```

Deploy the application and its prerequisites:

```bash
chmod +x bootstrap.sh
./bootstrap.sh
```

## Validate

Check node labels and taints:

```bash
kubectl get nodes --show-labels
kubectl describe nodes
```

Check application and MySQL Pods:

```bash
kubectl get pods -n todoapp
kubectl get pods -n mysql
```

Check Services, Ingress and storage:

```bash
kubectl get svc,ingress -A
kubectl get pv,pvc -A
```

Validate the Helm chart:

```bash
helm lint helm-chart/todoapp
helm template todoapp helm-chart/todoapp
```

Check the deployment output:

```bash
kubectl get all,cm,secret,ing -A
```

The deployment output is saved in `output.log`.

## Access the application

```bash
kubectl port-forward -n todoapp svc/todoapp-service 8080:80
```

Open:

- http://localhost:8080/
- http://localhost:8080/api/

## Cleanup

```bash
kind delete cluster --name todoapp
```