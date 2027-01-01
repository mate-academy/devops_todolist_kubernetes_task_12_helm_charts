# ToDo App Helm Charts

## Prerequisites
- Kind installed
- Helm 3 installed
- `kubectl` configured

## Deploy

```bash
chmod +x bootstrap.sh
./bootstrap.sh
```

## Validate Helm Release

```bash
helm list -n mateapp
helm status todoapp -n mateapp
```

Expected: release `todoapp` is `deployed`.

## Validate Resources

```bash
kubectl get all,cm,secret,ing -A
```

Expected: ToDo Deployment, Service, HPA, Secret, ConfigMap, Ingress, and MySQL StatefulSet, Service, Secret are present.

Validate PersistentVolumes and PersistentVolumeClaims explicitly, because `kubectl get all` does not include PV/PVC:

```bash
kubectl get pv,pvc -A
```

Expected: PV and PVC are present and `Bound`.

## Validate Application Access

```bash
curl -i http://localhost
```

Expected: HTTP `200 OK` with the ToDo app HTML.

## Validate output.log

The `output.log` file in the repository root contains the output of:

```bash
kubectl get all,cm,secret,ing -A
```

## Troubleshooting

If Helm install fails:

```bash
helm lint .infrastructure/helm-chart/todoapp
helm template todoapp .infrastructure/helm-chart/todoapp

```bash
helm lint helm-chart/todoapp
helm template todoapp helm-chart/todoapp
```

Check pod events:

```bash
kubectl describe pod -n mateapp <pod-name>
```
