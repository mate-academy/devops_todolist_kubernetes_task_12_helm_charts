## Verifying the Deployment of a Kubernetes Cluster Managed by Helm

To run the test, you must have the following installed: kind, kubectl, helm.

To run the script, execute it from the root of the repository:
```
bash bootstrap.sh
```

Context check:
```
kubectl config get-contexts
```
Expected result: The list contains context `kind-cluster`.

Verification of the Taints:
```
kubectl get nodes -l app=mysql -o custom-columns=NAME:.metadata.name,TAINTS:.spec.taints
```
Expected result: Nodes with `app=mysql` show `NoSchedule`.

Verification Ingress:
```
kubectl get ing -n todoapp
curl -i localhost/api/health
```
Expected result: `get ing` shows `todoapp-ingress`, and `curl` returns `200` and `Health OK`.

Verification of the todoapp namespace:
```
kubectl get all -n todoapp
kubectl get hpa -n todoapp
```
Expected result: Deployment `todoapp` in a state of 2/2, two pods `Running`, services `todoapp-service` and `todoapp-nodeport`. The HPA `todoapp` has min 2 and max 5 replicas.

Verifying a Helm Release:
```
helm list -A
helm status todoapp-release -n default
```
Expected result: the `todoapp-release` release in the `deployed` status. The release is set to "default" and the chart automatically creates the "todoapp" and "mysql" namespaces.

Checking the MySQL database:
```
kubectl get statefulsets -n mysql
kubectl get pods -n mysql -o wide
kubectl get svc -n mysql
```
Expected result: `mysql-0` and `mysql-1` with the status `Running`; the pods run on the nodes that have the app=mysql label and taint (cluster-worker, cluster-worker2).

Storage Check:
```
kubectl get pv
kubectl get pvc -A
```
Expected result: `todoapp-pvc-data` with the status `Bound`.

Checking the logs:
```
kubectl logs deployment/todoapp -n todoapp
kubectl logs mysql-0 -n mysql
```
Expected result: There are no tracebacks or database connection errors in the logs.

Comparison with `output.log`:
```
kubectl get all,cm,secret,ing -A | grep -E "mysql|todoapp"
grep -E "mysql|todoapp" output.log
```
Expected result: The resource names (Deployment, StatefulSet, services) and statuses (`Running`, `1/1`) match. The `AGE` values, IP addresses, and pod name suffixes may differ.