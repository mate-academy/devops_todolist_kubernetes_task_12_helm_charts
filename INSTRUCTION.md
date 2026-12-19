# Deploying the ToDo Application and MySQL with Helm Charts

## Scope and Changes Compared with main

This guide validates the Helm assignment in `README.md`. It uses the current files, the applicable command patterns from `THEORY.md`, and the presentation of `INSTRUCTION_example.md`. Commands below assume the default values. The comparison includes staged and working-tree changes against local `main`, because the homework has not been committed yet.

The work was implemented in this order:

1. **Prepared cluster deployment.** `bootstrap.sh` creates cluster `kind` from the existing `cluster.yml` when absent. That configuration defines one control-plane node and six workers: two workers labelled `app=mysql`, three labelled `app=todoapp`, and one without an application label. The script adds `app=mysql:NoSchedule` to the MySQL workers.
2. **Created the parent chart.** `helm-chart/todoapp/` contains `Chart.yaml`, `values.yaml`, `.helmignore`, and templates for Deployment, Services, ConfigMap, Secret, HPA, PV, PVC, Ingress, and RBAC. Resource names use `.Chart.Name`; references were updated with them.
3. **Moved application settings into values.** Namespace, image repository/tag, requests/limits, RollingUpdate, node affinity, HPA targets/bounds, storage sizes, and RBAC names are configurable. Secret data is generated with `range` and `b64enc`; another `range` creates the Deployment's Secret-backed environment variables. ServiceAccount names combine `.Chart.Name` with `todoapp.rbac.serviceName` in the account, Deployment, and RoleBinding.
4. **Created the MySQL subchart.** `helm-chart/todoapp/charts/mysql/` contains its own metadata, values, namespace, Secret, headless Service, ConfigMap, and StatefulSet templates. Namespace, image, replicas, storage, affinity, tolerations, requests, and limits are configurable. Secret data and environment references use `range`. The redundant fixed `GRANT` initialization SQL was removed; the MySQL image initializes the database/user from its configured environment on an empty data directory.
5. **Declared the dependency.** Parent `Chart.yaml` declares local chart `mysql`, version `0.1.0`, matching the child's `Chart.yaml`. The complete child chart is already in `charts/mysql/`; a repository download or a separate MySQL Helm installation is unnecessary. Both charts belong to release `todoapp-release`, stored in namespace `todoapp`; MySQL resources use namespace `mysql`.
6. **Extended bootstrap prerequisites.** The script installs ingress-nginx, patches controller scheduling, waits for rollout and admission validation, then installs `metricsServer.yml` and waits for both its Deployment and Metrics API before installing/upgrading the chart.
7. **Prepared validation deliverables.** `output.log` contains the required resource inventory. This `INSTRUCTION.md` describes validation. A standalone `todoapp-namespace.yml` was added, but bootstrap creates this namespace through Helm's `--create-namespace`; applying that file separately is unnecessary.

The task-related reference manifests in `.infrastructure/` were also aligned: application affinity now targets `todoapp`, the cluster-scoped PV no longer has a namespace, ingress uses class `nginx` and the matching regex rewrite, MySQL probes explicitly use TCP, and RBAC uses namespace `todoapp`. Bootstrap now deploys the charts instead of applying these legacy manifests individually. Do not deploy both sets of application manifests together.

## Prepare and Deploy

Run commands from the repository root containing `bootstrap.sh`, `cluster.yml`, `metricsServer.yml`, and `helm-chart/`. Use your fork and branch `develop`. Required deployment tools are Bash, Docker with a running daemon, kind, kubectl, and Helm supporting `apiVersion: v2` charts. HTTP checks below also use curl. Allow sufficient host resources for seven kind nodes and network access for manifests/images. Host ports `80`, `443`, `30007`, and `30008` must be available for the kind mappings.

Keep the application and MySQL database name, username, and password consistent in their respective values files. Do not print Secret values. If changing namespaces, also align the Helm namespace used by bootstrap and the application's database address. The default MySQL address corresponds to Pod `mysql-0`, Service `mysql`, namespace `mysql`, and port `3306`.

**Changes infrastructure; may change the current kubectl context when creating the cluster:**

```bash
bash bootstrap.sh
```

The script is already executable, so `./bootstrap.sh` is equivalent. Do not run each command inside it separately as an additional deployment step. Existing clusters are reused; editing `cluster.yml` does not reconfigure existing kind nodes.

### How bootstrap waits for prerequisites

| Stage | Implementation | Why it is needed / failure behavior |
| --- | --- | --- |
| Nodes | `kubectl --context kind-kind wait --for=condition=Ready nodes --all --timeout=120s` | Waits for usable nodes before installing prerequisites. |
| Scheduling | Taint MySQL-labelled workers; apply ingress-nginx before patching its Deployment | The patch selects Linux nodes with `ingress-ready=true`, configured on the control-plane node. Applying first prevents a missing-Deployment error. |
| Ingress controller | `kubectl --context kind-kind rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=180s` | Waits for the updated controller Deployment to become available. This alone does not verify admission connectivity through its Service. |
| Admission webhook | Repeated `kubectl create ingress ... --dry-run=server` requests | Validates an Ingress through the API server and webhook without saving it. This checks the path that previously returned `connection refused`. |
| Metrics Server | Apply `metricsServer.yml`, then wait for `deployment/metrics-server` in `kube-system`, timeout `180s` | Waits for the server's readiness check, rather than only the creation of its objects. |
| Metrics API | `kubectl --context kind-kind wait --for=condition=Available apiservice/v1beta1.metrics.k8s.io --timeout=120s` | Waits for API aggregation to reach Metrics Server. HPA needs this API to obtain CPU/memory metrics. |
| Application release | `helm upgrade --install todoapp-release helm-chart/todoapp/ --kube-context kind-kind --namespace todoapp --create-namespace` | Installs or updates the parent chart and its local MySQL dependency. |

In the webhook loop, `webhook_result=$(... 2>&1)` captures the command output and errors. Because the request is the condition of `if`, a temporary failure does not trigger `set -e`. Success executes `break`. Failure retries after `sleep 3`. `deadline=$((SECONDS + 120))` limits waiting to approximately two minutes, with a possible overrun for an in-flight request (`--request-timeout=15s`). On expiry, the script prints the last error and exits with status `1`.

The test Ingress is `webhook-readiness-check` in `ingress-nginx`, with class `nginx` and rule `bootstrap-check.invalid/=ingress-nginx-controller:80`. No DNS record is required: the test validates the object, not an HTTP visit to that hostname. Server dry-run leaves no Ingress to clean up.

The final Helm command has no `--wait`: bootstrap completion does not prove that MySQL and Django are ready. A chart dependency includes resources; it does not wait for database initialization before starting Django. Use the workload checks below after bootstrap. Initial application restarts must be investigated if they continue.

### Images

| Component | Reference and source |
| --- | --- |
| Application | `ikulyk404/todoapp:4.0.1`, from parent values; listens on container port `8080`. |
| MySQL | `mysql:8.0`, from child values; listens on `3306`. |
| Metrics Server | `registry.k8s.io/metrics-server/metrics-server:v0.7.0`, declared in `metricsServer.yml`. |
| Ingress controller | Observed in the running Deployment: `registry.k8s.io/ingress-nginx/controller:v1.15.1@sha256:594ceea76b01c592858f803f9ff4d2cb40542cae2060410b2c95f75907d659e1`. Bootstrap downloads its manifest from the upstream `main` URL, so a future installation may resolve to another image. |

Chart `appVersion: "1.16.0"` is metadata, not the application's configured image tag. No image digest is inferred for the unpinned application or MySQL tags. The current Metrics Server manifest uses `--kubelet-insecure-tls` for this local setup and collects metrics every `15s`.

## Validate the Helm Configuration Locally

**Purpose:** check shell syntax, both charts, and the explicit dependency without deploying anything.

```bash
bash -n bootstrap.sh
helm lint helm-chart/todoapp/ --with-subcharts
helm dependency list helm-chart/todoapp/
```

**Expected:** no Bash syntax error, zero failed charts, and the local MySQL dependency at version `0.1.0` present. A missing dependency means `charts/mysql/` or its name/version is inconsistent. Lint/render failures must be resolved before deployment; an icon recommendation is informational.

The table maps the mandatory values requirements to their implementation. Paths in the middle column are relative to that chart's own `values.yaml`.

| Chart / requirement | Values paths | Template to inspect |
| --- | --- | --- |
| todoapp namespace | `todoapp.namespace` | All namespaced application templates |
| todoapp Secret data and environment mapping | `todoapp.secrets` | `secret.yml` and `deployment.yml`, both using `range` |
| todoapp requests/limits | `todoapp.resources.requests`, `todoapp.resources.limits` | `deployment.yml` |
| RollingUpdate | `todoapp.strategy.type`, `maxSurge`, `maxUnavailable` | `deployment.yml` |
| Application repository/tag | `todoapp.image.repository`, `todoapp.image.version` | `deployment.yml` |
| Application node affinity key/values | `todoapp.affinity.nodeAffinity` | `deployment.yml` |
| HPA min/max and CPU/memory utilization | `todoapp.hpa` | `hpa.yml` |
| PV capacity / PVC request | `common.pv.storage`, `todoapp.storage.pvc.storage` | `pv.yml`, `pvc.yml` |
| ServiceAccount and RBAC names/references | `todoapp.rbac.serviceName`, `roleName`, `bindingName` | `deployment.yml`, `rbac.yml` |
| MySQL namespace and Secret data | `mysql.namespace`, `mysql.secrets` | `ns.yml`, namespaced templates, `secret.yml` with `range` |
| MySQL replicas and repository/tag | `mysql.replicas`, `mysql.image.repository`, `mysql.image.version` | `statefulSet.yml` |
| MySQL PVC request | `mysql.storage.pvc.storage` | `statefulSet.yml` volume claim template |
| MySQL affinity and tolerations | `mysql.affinity`, `mysql.tolerations` | `statefulSet.yml` |
| MySQL requests/limits | `mysql.resources.requests`, `mysql.resources.limits` | `statefulSet.yml` |

**Purpose:** demonstrate value overrides and matching references without changing the release. This adapts the theory's rendering/override workflow and prints only non-Secret templates.

```bash
helm template todoapp-release helm-chart/todoapp/ \
  --namespace todoapp \
  --set todoapp.rbac.serviceName=validation-reader \
  --set mysql.mysql.replicas=1 \
  --set mysql.mysql.resources.limits.cpu=900m \
  --show-only templates/deployment.yml \
  --show-only templates/rbac.yml \
  --show-only charts/mysql/templates/statefulSet.yml
```

**Expected:** `todoapp-validation-reader` in the ServiceAccount, Deployment, and RoleBinding subject; MySQL `replicas: 1` and CPU limit `900m`. These are rendering-only test values. If unchanged, the template is ignoring the relevant value. The doubled `mysql.mysql` is intentional: the first selects the subchart in the parent, the second selects the child's `mysql:` values group. Other values in the table can be checked by rendering their listed templates with a non-sensitive override.

**Purpose:** inspect the required loops without displaying credentials.

```bash
rg -n 'range|b64enc|secretKeyRef' \
  helm-chart/todoapp/templates/secret.yml \
  helm-chart/todoapp/templates/deployment.yml \
  helm-chart/todoapp/charts/mysql/templates/secret.yml
```

**Expected:** both Secret templates generate `data` through `range` and `b64enc`; the application Deployment loops over Secret keys and uses `secretKeyRef`. Missing loops do not satisfy the README even if the defaults deploy successfully. Resource metadata names and references should retain `.Chart.Name`; PV is cluster-scoped and has no namespace. Avoid unrestricted Helm rendering or Secret YAML dumps because they expose credentials.

## Validate the Running Deployment

All commands in this section inspect or wait; they do not deploy or restart workloads.

### Nodes and workload readiness

**Purpose:** verify labels/taints, scheduling, and readiness.

```bash
kubectl --context kind-kind get nodes --show-labels
kubectl --context kind-kind describe nodes -l app=mysql
kubectl --context kind-kind get pods -n mysql -o wide
kubectl --context kind-kind get pods -n todoapp -o wide
kubectl --context kind-kind rollout status statefulset/mysql -n mysql --timeout=180s
kubectl --context kind-kind rollout status deployment/todoapp -n todoapp --timeout=180s
helm list --kube-context kind-kind -n todoapp
```

**Expected:** seven Ready nodes; both MySQL workers carry `app=mysql:NoSchedule`. Default MySQL replicas `mysql-0` and `mysql-1` are ready on different `app=mysql` nodes. Application Pods are ready and prefer `app=todoapp` nodes; this is preferred affinity, not a hard placement requirement. Release `todoapp-release` is `deployed` with chart `todoapp-0.1.0`. Pending Pods suggest scheduling/storage issues; failed rollouts or increasing restarts require investigation. HPA may change the application replica count within its configured bounds.

### Storage, Services, Secrets, and RBAC

**Purpose:** verify resource connections without exposing Secret contents.

```bash
kubectl --context kind-kind get pv todoapp-pv-data
kubectl --context kind-kind get pvc -n todoapp
kubectl --context kind-kind get pvc -n mysql
kubectl --context kind-kind get svc -n todoapp
kubectl --context kind-kind get svc mysql -n mysql
kubectl --context kind-kind get secret todoapp-secret -n todoapp
kubectl --context kind-kind get secret mysql-secrets -n mysql
kubectl --context kind-kind get deployment todoapp -n todoapp \
  -o 'jsonpath={.spec.template.spec.serviceAccountName}{"\n"}'
kubectl --context kind-kind get serviceaccount todoapp-secrets-reader -n todoapp
kubectl --context kind-kind describe role todoapp-secrets-reader -n todoapp
kubectl --context kind-kind describe rolebinding todoapp-secrets-reader-binding -n todoapp
```

**Expected:** `todoapp-pvc-data` is Bound to `todoapp-pv-data`, with default `1Gi` and RWX. MySQL claims `mysql-data-mysql-0` and `mysql-data-mysql-1` are Bound, each `2Gi` and RWO. `todoapp-service` exposes port `80` to container port `8080`; `todoapp-nodeport` uses `30007`; headless Service `mysql` shows `CLUSTER-IP: None` and port `3306`. The named Secrets exist; standard table output shows metadata/counts, not values. Deployment uses `todoapp-secrets-reader`; its Role allows `get`, `watch`, and `list` on Secrets in `todoapp`, and the binding references that Role and ServiceAccount. Missing objects, unbound claims, or mismatched references indicate an incomplete deployment. MySQL readiness alone does not prove application database authentication.

### Ingress, Metrics API, and HPA

**Purpose:** confirm prerequisites and actual metrics availability.

```bash
kubectl --context kind-kind get deployment ingress-nginx-controller -n ingress-nginx
kubectl --context kind-kind get svc ingress-nginx-controller-admission -n ingress-nginx
kubectl --context kind-kind get deployment metrics-server -n kube-system
kubectl --context kind-kind get apiservice v1beta1.metrics.k8s.io
kubectl --context kind-kind top pods -n todoapp
kubectl --context kind-kind get hpa todoapp -n todoapp
kubectl --context kind-kind describe hpa todoapp -n todoapp
kubectl --context kind-kind get ingress todoapp-ingress -n todoapp
curl --fail --silent --show-error http://localhost/api/health
curl --fail --silent --show-error http://localhost/api/ready
curl --silent --show-error --output /dev/null --write-out '%{http_code}\n' http://localhost/
```

**Expected:** both prerequisite Deployments are ready; admission Service exists; Metrics API is Available; `top` returns usage; HPA shows numerical CPU and memory utilization, targets `70%`, bounds `2..5`, and `ScalingActive=True`. HPA does not need to scale above two under low load. Missing metrics or `FailedGetResourceMetric` means its data path is not ready. First samples may take time after startup.

Ingress uses class `nginx` and forwards requests to `todoapp-service:80`. HTTP results should be `Health OK`, `Readiness OK`, and status `200`. The application deliberately returns readiness failure for about 30 seconds after server startup. Persistent connection failures require checking controller/Service endpoints and application readiness. The kind host mappings make `http://localhost/` the primary access path; an external LoadBalancer address is not required for this check.

## Observed Verification Evidence

Observed on **2026-12-19** while preparing this document, using the existing `kind-kind` cluster; bootstrap was not rerun:

| Check | Observed result |
| --- | --- |
| Nodes | Seven Ready nodes; two MySQL workers have `app=mysql:NoSchedule`. |
| Application Pods | Both `todoapp-744497b84c-*` Pods were `1/1 Running`; restart counts were 2 and 3, with the latest restarts roughly 82 minutes earlier. |
| MySQL | `mysql-0` and `mysql-1` were `1/1 Running`, with zero restarts. |
| Storage | Application PVC was Bound to `todoapp-pv-data`; both `mysql-data-mysql-*` PVCs were Bound. |
| Prerequisites | Ingress controller and Metrics Server each reported `1/1` ready; Metrics API reported `Available=True: Passed`. |
| HPA | CPU `11%/70%`, memory `27%/70%`, two replicas, min two/max five. |
| HTTP | `/`, `/api/health`, and `/api/ready` each returned HTTP `200`. |
| Release and identity | Release revision 1 was `deployed`; Deployment used `todoapp-secrets-reader` and image `ikulyk404/todoapp:4.0.1`. |
| Local checks | `bash -n` passed; Helm lint passed both charts; the rendering-only ServiceAccount, MySQL replica, and CPU-limit overrides matched the expected values above. |

These observations establish readiness at inspection time, not a fresh-cluster test or proof of every application operation. Earlier chat diagnostics found transient database startup and migration errors; no new log investigation or load-scaling test was performed for this document. The learner reported approximately three minutes for deployment; that duration was not independently timed here. No resources or database records were changed during documentation preparation.

## Save Evidence and Submit

**Writes a local file; does not modify cluster resources.** After validation, refresh the resource inventory required by README:

```bash
kubectl --context kind-kind get all,cm,secret,ing -A > output.log
```

**Expected:** a nonempty root `output.log` containing workload, ConfigMap, Secret metadata, and Ingress tables, with healthy workloads and numerical HPA targets. If missing or showing failures, resolve those failures and regenerate it. Do not replace this command with unrestricted Secret YAML/JSON output. The inventory was not regenerated while writing this document.

The repository is a fork of the Mate Academy assignment, as verified in the earlier review. After final review, include the task files, current `output.log`, and `INSTRUCTION.md` in your commit, push the homework branch, create a PR with the changes, and submit its URL on the learning platform. This guide was prepared before the homework commit; PR creation and platform submission remain learner actions. No screenshot or prior RBAC exercise is required by this README.

## SUMMARY

1. Start Docker and open a terminal in the repository root. Confirm the application and MySQL values agree on database credentials and the database address.
2. Run `bash bootstrap.sh`. It creates/reuses kind, prepares node scheduling, waits for ingress admission, waits for Metrics Server and Metrics API, and installs the application plus MySQL.
3. Run the MySQL and application `rollout status` commands above. Continue when both finish successfully.
4. Open `http://localhost/`. Check the health/readiness URLs and `kubectl --context kind-kind get hpa -n todoapp`; expect a working page and numerical metrics.
5. Save `kubectl --context kind-kind get all,cm,secret,ing -A > output.log`, then complete the commit, PR, and platform submission.
