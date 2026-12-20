# INSTRUCTION.md

# TodoApp Kubernetes Deployment — Validation Guide

This document describes how to validate the Kubernetes infrastructure and TodoApp deployment using **kind, kubectl, and Helm**.

## 1. Prerequisites

Make sure the following tools are installed and available:

- Docker Desktop
- kind
- kubectl
- Helm

Verify their availability:

```bash
docker --version
kind version
kubectl version --client
helm version
```

Make sure Docker Desktop is running before proceeding.

## 2. Create the Kubernetes Cluster

From the project root directory, create the kind cluster using the provided `cluster.yml` configuration:

```bash
kind create cluster --name todoapp --config cluster.yml
```

Verify that the cluster has been created:

```bash
kubectl cluster-info
kubectl get nodes
```

**Expected result:**

- The cluster is accessible.
- The control-plane node and worker nodes are present.
- All nodes eventually reach the `Ready` status.

> If a cluster with the same name already exists, inspect it before creating another one:
>
> ```bash
> kind get clusters
> ```

## 3. Inspect Node Labels and Taints

Display all cluster nodes together with their labels:

```bash
kubectl get nodes --show-labels
```

Inspect the taints assigned to each node:

```bash
kubectl describe nodes
```

Check that the intended workload labels are present:

- MySQL nodes: `app=mysql`
- TodoApp nodes: `app=todoapp`

## 4. Configure MySQL Node Taints

Apply the `NoSchedule` taint to every node labelled `app=mysql`:

```bash
kubectl get nodes -l app=mysql -o name | xargs -r -I {} kubectl taint {} app=mysql:NoSchedule --overwrite
```

Verify the taints:

```bash
kubectl describe nodes -l app=mysql
```

**Expected result:**

MySQL nodes contain the following taint:

```text
app=mysql:NoSchedule
```

This prevents pods that do not tolerate the taint from being scheduled on those nodes.

## 5. Validate the Helm Chart Before Deployment

Run Helm's client-side dry run from the project root:

```bash
helm upgrade --install todoapp helm-chart/todoapp/ \
  --namespace todoapp \
  --create-namespace \
  --dry-run=client
```

Review the rendered Kubernetes manifests.

Verify the following:

| Resource | Expected namespace |
|---|---|
| TodoApp Deployment | `todoapp` |
| TodoApp Services | `todoapp` |
| TodoApp ConfigMap | `todoapp` |
| TodoApp Secret | `todoapp` |
| ServiceAccount | `todoapp` |
| Role and RoleBinding | `todoapp` |
| PersistentVolumeClaim | `todoapp` |
| PersistentVolume | Cluster-scoped |
| MySQL StatefulSet | `mysql` |
| MySQL Service | `mysql` |
| MySQL Secret | `mysql` |
| MySQL ConfigMap | `mysql` |

Also verify:

- The TodoApp Deployment uses the `secrets-reader` ServiceAccount.
- TodoApp node affinity targets `app=todoapp`.
- MySQL required node affinity targets `app=mysql`.
- MySQL pods tolerate `app=mysql:NoSchedule`.
- MySQL pod anti-affinity prevents the two replicas from being scheduled on the same node.
- The MySQL initialization ConfigMap is mounted at `/docker-entrypoint-initdb.d`.

## 6. Deploy the Application

Install the Helm release:

```bash
helm upgrade --install todoapp helm-chart/todoapp/ \
  --namespace todoapp \
  --create-namespace
```

Verify the release:

```bash
helm list -A
```

**Expected result:**

The `todoapp` release should appear in the `todoapp` namespace with status `deployed`.

## 7. Validate Kubernetes Resources

Inspect the resources across all namespaces:

```bash
kubectl get all -A
```

Inspect ConfigMaps and Secrets:

```bash
kubectl get configmaps,secrets -A
```

Inspect PersistentVolumes and PersistentVolumeClaims:

```bash
kubectl get pv,pvc -A
```

Inspect the application and MySQL workloads individually:

```bash
kubectl get deployment,statefulset -A
```

**Expected result:**

- TodoApp Deployment is created in `todoapp`.
- MySQL StatefulSet is created in `mysql`.
- Two MySQL replicas are configured.
- TodoApp Services are created.
- Required ConfigMaps, Secrets and storage resources exist.

## 8. Validate Pod Scheduling

Display pods together with the nodes on which they are running:

```bash
kubectl get pods -A -o wide
```

Inspect MySQL pod placement:

```bash
kubectl get pods -n mysql -o wide
```

Inspect TodoApp pod placement:

```bash
kubectl get pods -n todoapp -o wide
```

**Expected result:**

- MySQL pods are scheduled on nodes labelled `app=mysql`.
- MySQL pods are distributed across different nodes because of required pod anti-affinity.
- TodoApp pods prefer nodes labelled `app=todoapp`.
- Running application pods eventually reach `1/1 Running`.

If pods remain in `Pending`, inspect their scheduling events:

```bash
kubectl describe pod <pod-name> -n <namespace>
```

## 9. Validate Persistent Storage

Inspect the PersistentVolume:

```bash
kubectl describe pv pv-data
```

Inspect the PersistentVolumeClaim:

```bash
kubectl describe pvc pvc-data -n todoapp
```

**Expected result:**

The PVC should eventually reach the `Bound` status.

For MySQL, inspect the StatefulSet-generated PVCs:

```bash
kubectl get pvc -n mysql
```

Each MySQL replica should have its own PersistentVolumeClaim.

## 10. Validate Services and Application Connectivity

Inspect the Services:

```bash
kubectl get svc -n todoapp
kubectl get svc -n mysql
```

Verify that the TodoApp NodePort Service exposes port `30007`:

```bash
kubectl describe svc todoapp-nodeport -n todoapp
```

Test the application through port forwarding:

```bash
kubectl port-forward svc/todoapp-service -n todoapp 8080:80
```

In another terminal, test the application:

```bash
curl http://localhost:8080
```

The application should return an HTTP response.

> Port forwarding is used here to test the Service independently of kind's host-to-NodePort networking configuration.

## 11. Validate Horizontal Pod Autoscaling

Inspect the HPA:

```bash
kubectl get hpa -n todoapp
kubectl describe hpa todoapp -n todoapp
```

**Expected result:**

- Minimum replicas: 2
- Maximum replicas: 5
- CPU target utilization: 70%
- Memory target utilization: 70%

Check that resource metrics are available:

```bash
kubectl top pods -n todoapp
```

If metrics are unavailable, check whether the cluster has a functioning metrics-server.

## 12. Validate RBAC Configuration

Inspect the ServiceAccount:

```bash
kubectl get serviceaccount secrets-reader -n todoapp
```

Inspect the Role:

```bash
kubectl describe role secrets-reader -n todoapp
```

Inspect the RoleBinding:

```bash
kubectl describe rolebinding secrets-reader-binding -n todoapp
```

Verify that the ServiceAccount can read Secrets in the `todoapp` namespace:

```bash
kubectl auth can-i get secrets \
  --as=system:serviceaccount:todoapp:secrets-reader \
  -n todoapp
```

**Expected result:**

```text
yes
```

## 13. Collect Validation Output

From the project root directory, execute:

```bash
kubectl get all,cm,secret,ing -A > output.log
```

This creates `output.log` containing the current Kubernetes resource overview across all namespaces.

Inspect the generated file:

```bash
cat output.log
```

In Windows PowerShell, use:

```powershell
Get-Content .\output.log
```

Make sure `output.log` is saved in the project root before submitting the assignment.