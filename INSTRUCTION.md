# Instructions

## Prerequisites

- Docker
- kind
- kubectl
- Helm

## Deploy

Run the bootstrap script from the root of the repository:

```bash
bash bootstrap.sh
```

The script creates a `kind` cluster, taints the `app=mysql` nodes, installs the Ingress controller and deploys the `todoapp` Helm chart (with the `mysql` sub-chart and Ingress).

## Validate

1. Check that the Helm release is deployed:

    ```bash
    helm list -A
    ```

2. Check that all pods are running:

    ```bash
    kubectl get pods -n mysql-mysql
    kubectl get pods -n todoapp-todoapp
    ```

3. Check all resources:

    ```bash
    kubectl get all,cm,secret,ing -A
    ```

4. Open the application in a browser:

    - via Ingress: http://localhost/
    - via NodePort: http://localhost:30007/

## Cleanup

```bash
helm uninstall todoapp
kind delete cluster
```
