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

Verifying a Helm Release:
```
helm list -A
helm status todoapp-release
```
Expected result: the `todoapp-release` release in the `deployed` status.

Checking the MySQL database:
```
kubectl get statefulsets -n mysql
kubectl get pods -n mysql -o wide
kubectl get svc -n mysql
```
Expected result: `mysql-0` and `mysql-1` with the status `Running`; the pods are located on nodes with the tag (`cluster-worker`, `cluster-worker2`).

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
kubectl get pods -A
grep -E "mysql|todoapp" output.log | head
```
Expected result: The resource names (Deployment, StatefulSet, services) and statuses (`Running`, `1/1`) match. The `AGE` values, IP addresses, and pod name suffixes may differ.