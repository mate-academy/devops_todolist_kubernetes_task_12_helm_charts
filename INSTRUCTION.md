# Deployment Instructions

## 1. Prerequisites
Make sure Docker is running and the following tools are installed:
- Docker
- kubectl
- kind
- Helm

## 2. Deploy the application
### New cluster
Run from the repository root:
```bash
bash bootstrap.sh
```
### Existing cluster
If the cluster, node taints, Ingress Controller
and Metrics Server are already configured, run:
```bash
kubectl config use-context kind-helm
helm upgrade --install dev .infrastructure/helm-chart/todoapp
```
If any prerequisites are missing, execute the corresponding
commands from bootstrap.sh before deploying the Helm chart.
Do not recreate the existing cluster.

## 3. Verify the Helm release
```bash
helm list -A
```
The release status should be `deployed`.

## 4. Verify Kubernetes resources
```bash
kubectl get nodes
kubectl get pods -A
kubectl get pvc -A
kubectl get all,cm,secret,ing -A
```
The Todoapp and MySQL pods should be running and ready.

## 5. Validate autoscaling
```bash
kubectl get hpa -A
kubectl top pods -A
```

## 6. Generate the output log
```bash
kubectl get all,cm,secret,ing -A > output.log
```
The output.log file should be located in the root of the repository.