# Todoapp Helm chart

## Requirements
- Docker Desktop
- kind
- kubectl
- Helm

## How to deploy
1. Make sure Docker Desktop is running.
2. Run the bootstrap script from the repository root:

   ./bootstrap.sh

The script creates a kind cluster from `cluster.yml`, taints the nodes labeled `app=mysql`, installs the ingress controller and installs the `todoapp` Helm chart with the `mysql` subchart.

## Chart structure
- `.infrastructure/helm-chart/todoapp` - main chart (namespace, secrets, configmap, pv/pvc, hpa, deployment, services, rbac).
- `.infrastructure/helm-chart/todoapp/charts/mysql` - mysql subchart (statefulset, service, configmap, secret, namespace).
- All configurable values are in `values.yaml` of each chart.

## Verify
kubectl get pods -n todoapp
kubectl get pods -n mysql

The result of `kubectl get all,cm,secret,ing -A` is saved in `output.log`.

## Cleanup
kind delete cluster

## Verify deployed resources and Ingress
kubectl get all,cm,secret,ing -A
kubectl get ing -n todoapp

The Ingress `todoapp-ingress` must be listed in the `todoapp` namespace.
