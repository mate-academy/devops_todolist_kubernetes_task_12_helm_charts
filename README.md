# Todo App: Helm Chart

My solution to a Mate Academy DevOps task: deploying a Django todo app with MySQL to Kubernetes using Helm.

**Tech:** Kubernetes, Helm, kind, Docker, MySQL 8.0

## What I did
- Created a Helm chart for the app with a MySQL subchart
- Made secrets, resources, affinity, autoscaling and storage configurable through `values.yaml`
- Deployed the chart to a local multi-node kind cluster
- Debugged resource naming, node affinity and storage binding issues

## Run
Requires Docker, kind, kubectl and Helm.
```bash
./bootstrap.sh
kubectl get pods -A
```
When the pods are `Running`, open http://localhost:30007

Validation steps: [INSTRUCTION.md](INSTRUCTION.md)

---

## Original task
1. Spin up a cluster with `kind` from `cluster.yml`
2. Inspect node labels and taints; taint `app=mysql` nodes with `app=mysql:NoSchedule`
3. Create a `todoapp` Helm chart with a `mysql` sub-chart and an explicit dependency between them
4. Control namespaces, secrets, images, resources, affinity, autoscaling and storage through `values.yaml`
5. Put all deployment commands in `bootstrap.sh`
6. Save the output of `kubectl get all,cm,secret,ing -A` to `output.log`
7. Describe validation steps in `INSTRUCTION.md`
