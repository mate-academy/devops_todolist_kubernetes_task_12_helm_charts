# Helm chart for the ToDo application

The chart `todoapp` (`.infrastructure/helm-chart/todoapp`) deploys the application. It has the sub-chart `mysql` (`.infrastructure/helm-chart/todoapp/charts/mysql`), declared in `Chart.yaml` of `todoapp` under `dependencies`.

| Chart | Resources (all names start with the chart name) |
|---|---|
| `todoapp` | Namespace, Secret, ServiceAccount, Role, RoleBinding, PersistentVolume, PersistentVolumeClaim, Service, Deployment, HorizontalPodAutoscaler, Ingress |
| `mysql` | Namespace, Secret, headless Service, StatefulSet |

Everything that can be tuned (namespaces, secrets, resources, RollingUpdate, image, node affinity, tolerations, HPA, PV and PVC sizes, service account name, replicas) is in the `values.yaml` files of the charts.

## Prerequisites
Docker, `kind`, `kubectl` and `helm` installed. Ports 80 and 443 on the host must be free. Start from a clean cluster: the charts create the namespaces `todoapp-ns` and `mysql-ns`, so they must not exist yet.
The nodes labeled `app=mysql` and `app=todoapp` are defined in `cluster.yml`.

## Deploy
Run from the root of the repository (Linux, macOS, WSL or Git Bash):
```bash
bash bootstrap.sh
```
The script:
1. creates the kind cluster `todoapp` from `cluster.yml`;
2. prints the labels and the taints of the nodes;
3. taints the nodes labeled `app=mysql` with `app=mysql:NoSchedule`;
4. installs the ingress controller;
5. installs the Helm chart `todoapp` together with its `mysql` sub-chart and waits until the StatefulSet and the Deployment are rolled out.

## How to validate
1. The chart is valid and renders:
   ```bash
   helm lint ./.infrastructure/helm-chart/todoapp
   helm template todoapp ./.infrastructure/helm-chart/todoapp
   ```
   Expected: `0 chart(s) failed`.
2. The release is deployed:
   ```bash
   helm list
   ```
   Expected: the release `todoapp` with the status `deployed`.
3. Node labels and taints:
   ```bash
   kubectl get nodes --show-labels
   kubectl describe nodes | grep -E "^Name:|^Taints:"
   ```
   Expected: the nodes labeled `app=mysql` have the taint `app=mysql:NoSchedule`.
4. MySQL pods run on different tainted `app=mysql` nodes, application pods run on other nodes:
   ```bash
   kubectl get pods -n mysql-ns -o wide
   kubectl get pods -n todoapp-ns -o wide
   ```
   Expected: `mysql-statefulset-0` and `mysql-statefulset-1` are `Running` on two different nodes, the `todoapp-deployment` pods are `Running`.
5. All resources of both charts:
   ```bash
   kubectl get all,cm,secret,ing -A
   ```
   Expected: resources with the prefixes `todoapp-` and `mysql-` in the namespaces `todoapp-ns` and `mysql-ns`. The output of this command is saved in `output.log`.
6. Secrets are mapped to environment variables by `range`:
   ```bash
   kubectl exec -n todoapp-ns deployment/todoapp-deployment -- printenv DB_HOST DB_NAME DB_USER
   ```
   Expected: `mysql-statefulset-0.mysql-service.mysql-ns.svc.cluster.local`, `app_db` and `todo_user`.
7. The application answers through the ingress:
   ```bash
   curl -i http://localhost/
   ```
   Expected: status `200`.
8. The values really control the resources (change a value and check the result):
   ```bash
   helm upgrade todoapp ./.infrastructure/helm-chart/todoapp --set hpa.maxReplicas=6
   kubectl get hpa -n todoapp-ns
   ```
   Expected: `MAXPODS` is `6`. Return to the default with `helm upgrade todoapp ./.infrastructure/helm-chart/todoapp`.

   Note: the HPA shows `<unknown>` for the CPU and memory targets because the kind cluster has no metrics-server installed.

## Save the output
After the pods are `Running`, run in Linux, macOS, WSL or Git Bash:
```bash
kubectl get all,cm,secret,ing -A > output.log
```
In Windows PowerShell `>` writes UTF-16, so use Git Bash for this command.

## Cleanup
```bash
helm uninstall todoapp
kind delete cluster --name todoapp
```
