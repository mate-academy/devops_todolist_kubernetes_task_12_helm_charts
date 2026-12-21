# Deploying the ToDo Application and MySQL with Helm Charts

## Scope and Changes Compared with main

This guide validates the Helm assignment in `README.md`. It uses the current files, the applicable command patterns from `THEORY.md`, and the presentation of `INSTRUCTION_example.md`. Commands below assume the default values. The comparison includes committed, staged, and working-tree changes against local `main`. The chart has been moved under `.infrastructure/` following mentor feedback. Current validation observations below replace the earlier cluster snapshot.

The work was implemented in this order:

1. **Prepared cluster deployment.** `bootstrap.sh` creates cluster `kind` from the existing `cluster.yml` when absent. That configuration defines one control-plane node and six workers: two workers labelled `app=mysql`, three labelled `app=todoapp`, and one without an application label. Before adding `app=mysql:NoSchedule`, the script prints node labels with `get nodes --show-labels` and inspects the MySQL workers with `describe nodes -l app=mysql`.
2. **Created and relocated the parent chart.** `.infrastructure/helm-chart/todoapp/` contains `Chart.yaml`, `values.yaml`, `.helmignore`, and templates for Deployment, Services, ConfigMap, Secret, HPA, PV, PVC, Ingress, and RBAC. Resource names use `.Chart.Name`; references were updated with them. The current chart path is `.infrastructure/helm-chart/todoapp/`, as expected by the assignment validator; the old root-level chart path is no longer used.
3. **Moved application settings into values.** Namespace, image repository/tag, requests/limits, RollingUpdate, node affinity, HPA targets/bounds, storage sizes, and RBAC names are configurable. Secret data is generated with `range` and `b64enc`; another `range` creates the Deployment's Secret-backed environment variables. ServiceAccount names combine `.Chart.Name` with `todoapp.rbac.serviceName` in the account, Deployment, and RoleBinding.
4. **Created the MySQL subchart.** `.infrastructure/helm-chart/todoapp/charts/mysql/` contains its own metadata, values, namespace, Secret, headless Service, ConfigMap, and StatefulSet templates. Namespace, image, replicas, storage, affinity, tolerations, requests, and limits are configurable. Secret data and environment references use `range`. The redundant fixed `GRANT` initialization SQL was removed; the MySQL image initializes the database/user from its configured environment on an empty data directory. The ConfigMap is now `mysql-config`, and the StatefulSet references the same chart-derived name. Full affinity and toleration structures are stored in values and inserted through `toYaml` and `nindent 8`. The PVC definition remains under the StatefulSet-level `volumeClaimTemplates`, outside the Pod scheduling block.
5. **Declared the dependency.** Parent `Chart.yaml` declares local chart `mysql`, version `0.1.0`, matching the child's `Chart.yaml`. The complete child chart is already in `charts/mysql/`; a repository download or a separate MySQL Helm installation is unnecessary. Both charts belong to release `todoapp-release`, stored in namespace `todoapp`; MySQL resources use namespace `mysql-mysql`. Its name is formed consistently as `{{ .Chart.Name }}-{{ .Values.mysql.namespace }}`: chart name `mysql` plus configured suffix `mysql`. Changing the suffix requires updating the application database address as well.
6. **Extended bootstrap prerequisites.** The script installs ingress-nginx, patches controller scheduling, waits for rollout and admission validation, then installs `metricsServer.yml` and waits for both its Deployment and Metrics API before installing/upgrading the chart.
7. **Prepared validation deliverables.** `output.log` contains the required resource inventory. This `INSTRUCTION.md` describes validation. A standalone `todoapp-namespace.yml` was added, but bootstrap creates this namespace through Helm's `--create-namespace`; applying that file separately is unnecessary.

The task-related reference manifests in `.infrastructure/` were also aligned: application affinity now targets `todoapp`, the cluster-scoped PV no longer has a namespace, ingress uses class `nginx` and the matching regex rewrite, MySQL probes explicitly use TCP, and RBAC uses namespace `todoapp`. Bootstrap now deploys the charts instead of applying these legacy manifests individually. Do not deploy both sets of application manifests together.

## Prepare and Deploy

Run commands from the repository root containing `bootstrap.sh`, `cluster.yml`, `metricsServer.yml`, and `.infrastructure/helm-chart/`. Use your fork and branch `develop`. Required deployment tools are Bash, Docker with a running daemon, kind, kubectl, Helm supporting `apiVersion: v2` charts, and Python 3 with PyYAML installed. HTTP checks below also use curl. Allow sufficient host resources for seven kind nodes and network access for manifests/images. Host ports `80`, `443`, `30007`, and `30008` must be available for the kind mappings.

Keep the application and MySQL database name, username, and password consistent in their respective values files. Do not print Secret values. If changing namespaces, also align the Helm namespace used by bootstrap and the application's database address. The current address derived from the resource names is `mysql-0.mysql.mysql-mysql.svc.cluster.local`: Pod `mysql-0`, headless Service `mysql`, namespace `mysql-mysql`, port `3306`. The configured application address was checked against that derived address without displaying Secret contents. The current StatefulSet is named `mysql`, not `mysql-stateful-set`. Changing a StatefulSet name or namespace does not migrate existing database storage.

**Changes infrastructure; may change the current kubectl context when creating the cluster:**

```bash
bash bootstrap.sh
```

The script is already executable, so `./bootstrap.sh` is equivalent. Do not run each command inside it separately as an additional deployment step. Existing clusters are reused; editing `cluster.yml` does not reconfigure existing kind nodes.

### How bootstrap waits for prerequisites

Bootstrap checks `import yaml` before creating or modifying infrastructure. It then reads `todoapp.namespace` from the parent `values.yaml` using `yaml.safe_load` and uses that same namespace for Helm and `--create-namespace`.

**Purpose:** verify the parser dependency without deploying anything.

```bash
python3 -c 'import yaml; print("PyYAML is available")'
```

**Expected:** `PyYAML is available`. A missing Python executable or `ModuleNotFoundError` means the prerequisites are incomplete; install PyYAML into the Python environment used by `python3` before running bootstrap.


| Stage | Implementation | Why it is needed / failure behavior |
| --- | --- | --- |
| Nodes | `kubectl --context kind-kind wait --for=condition=Ready nodes --all --timeout=120s` | Waits for usable nodes before installing prerequisites. |
| Scheduling | Taint MySQL-labelled workers; apply ingress-nginx before patching its Deployment | The patch selects Linux nodes with `ingress-ready=true`, configured on the control-plane node. Applying first prevents a missing-Deployment error. |
| Ingress controller | `kubectl --context kind-kind rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=180s` | Waits for the updated controller Deployment to become available. This alone does not verify admission connectivity through its Service. |
| Admission webhook | Repeated `kubectl create ingress ... --dry-run=server` requests | Validates an Ingress through the API server and webhook without saving it. This checks the path that previously returned `connection refused`. |
| Metrics Server | Apply `metricsServer.yml`, then wait for `deployment/metrics-server` in `kube-system`, timeout `180s` | Waits for the server's readiness check, rather than only the creation of its objects. |
| Metrics API | `kubectl --context kind-kind wait --for=condition=Available apiservice/v1beta1.metrics.k8s.io --timeout=120s` | Waits for API aggregation to reach Metrics Server. HPA needs this API to obtain CPU/memory metrics. |
| Application release | `helm upgrade --install` with the default values, optional local values, `--namespace "$namespace"`, and `--create-namespace` | Installs or updates both charts. The release namespace comes from `todoapp.namespace`; it defaults to `todoapp`. |

In the webhook loop, `webhook_result=$(... 2>&1)` captures the command output and errors. Because the request is the condition of `if`, a temporary failure does not trigger `set -e`. Success executes `break`. Failure retries after `sleep 3`. `deadline=$((SECONDS + 120))` limits waiting to approximately two minutes, with a possible overrun for an in-flight request (`--request-timeout=15s`). On expiry, the script prints the last error and exits with status `1`.

The test Ingress is `webhook-readiness-check` in `ingress-nginx`, with class `nginx` and rule `bootstrap-check.invalid/=ingress-nginx-controller:80`. No DNS record is required: the test validates the object, not an HTTP visit to that hostname. Server dry-run leaves no Ingress to clean up.

The final Helm command has no `--wait`: bootstrap completion does not prove that MySQL and Django are ready. A chart dependency includes resources; it does not wait for database initialization before starting Django. Use the workload checks below after bootstrap. Initial application restarts must be investigated if they continue.

### Images

| Component | Reference and source |
| --- | --- |
| Application | `ikulyk404/todoapp:4.0.1`, from parent values; listens on container port `8080`. |
| MySQL | `mysql:8.0`, from child values; listens on `3306`. |
| Metrics Server | `registry.k8s.io/metrics-server/metrics-server:v0.7.0`, declared in `metricsServer.yml`. |
| Ingress controller | Selected by the upstream manifest downloaded from `https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml`. The successful bootstrap run used `registry.k8s.io/ingress-nginx/controller:v1.15.1@sha256:594ceea76b01c592858f803f9ff4d2cb40542cae2060410b2c95f75907d659e1`, as shown in its image-pull events. The URL tracks `main`, so future installations may select another image. |

Chart `appVersion: "1.16.0"` is metadata, not the application's configured image tag. No image digest is inferred for the unpinned application or MySQL tags. The current Metrics Server manifest uses `--kubelet-insecure-tls` for this local setup and collects metrics every `15s`.

## Validate the Helm Configuration Locally

**Purpose:** check shell syntax, both charts, and the explicit dependency without deploying anything.

```bash
bash -n bootstrap.sh
helm lint .infrastructure/helm-chart/todoapp/ --with-subcharts
helm dependency list .infrastructure/helm-chart/todoapp/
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
| MySQL namespace and Secret data | `mysql.namespace` (suffix after `.Chart.Name`), `mysql.secrets` | `ns.yml` and all namespaced child templates use the same combined namespace; `secret.yml` uses `range` |
| MySQL replicas and repository/tag | `mysql.replicas`, `mysql.image.repository`, `mysql.image.version` | `statefulSet.yml` |
| MySQL PVC request | `mysql.storage.pvc.storage` | `statefulSet.yml` volume claim template |
| MySQL affinity and tolerations | Complete object `mysql.affinity`, list `mysql.tolerations` | `statefulSet.yml`, using `toYaml` and `nindent 8` |
| MySQL requests/limits | `mysql.resources.requests`, `mysql.resources.limits` | `statefulSet.yml` |

### Complete MySQL scheduling structures

The child values now contain Kubernetes-shaped objects rather than only separate key/value shortcuts. `mysql.affinity` contains both `nodeAffinity` and `podAntiAffinity`; `mysql.tolerations` is a list. This makes operators, topology keys, rule types, and additional list items configurable together with labels.

The StatefulSet inserts them inside `spec.template.spec`:

```yaml
      tolerations:
        {{- toYaml .Values.mysql.tolerations | nindent 8 }}
      affinity:
        {{- toYaml .Values.mysql.affinity | nindent 8 }}
```

`toYaml` serializes the values into YAML. `nindent 8` starts a new line and indents that YAML by eight spaces, below keys indented by six spaces. The default rules require `app=mysql` nodes, keep matching MySQL Pods on different hostnames, and tolerate `app=mysql:NoSchedule`. Toleration permits scheduling on a tainted node; affinity selects the intended nodes. `volumeClaimTemplates:` has two leading spaces and belongs to the outer StatefulSet `spec`; it must not be removed or moved into the Pod spec when editing scheduling.

**Purpose:** demonstrate value overrides and matching references without changing the release. This adapts the theory's rendering/override workflow and prints only non-Secret templates.

```bash
helm template todoapp-release .infrastructure/helm-chart/todoapp/ \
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
  .infrastructure/helm-chart/todoapp/templates/secret.yml \
  .infrastructure/helm-chart/todoapp/templates/deployment.yml \
  .infrastructure/helm-chart/todoapp/charts/mysql/templates/secret.yml
```

**Expected:** both Secret templates generate `data` through `range` and `b64enc`; the application Deployment loops over Secret keys and uses `secretKeyRef`. Missing loops do not satisfy the README even if the defaults deploy successfully. Resource metadata names and references should retain `.Chart.Name`; PV is cluster-scoped and has no namespace. Avoid unrestricted Helm rendering or Secret YAML dumps because they expose credentials.


## Development Storage Limitation

The application PV uses hostPath and declares ReadWriteMany.
This access mode does not create shared network storage.

In this local kind setup, the host directory /tmp is mounted at
/data inside the nodes. Any sharing depends on these mounts
pointing to the same directory on the same Docker host.

This configuration is intended only for the local learning
environment. It does not provide portable shared storage across
machines and must not be relied on for shared application data
in a real multi-node deployment.

A deployment that requires shared files across nodes must use
storage that actually supports ReadWriteMany, such as an
appropriately configured NFS-backed volume.



## Development Credentials and Local Overrides

The chart values contain dummy credentials intended only for this local learning environment. The configured application password and MySQL password must match. Do not reuse these values outside the local setup or commit real passwords, application secret keys, or private values files. Base64 encoding in Kubernetes Secrets is not encryption.

Run bootstrap from the repository root. If `values.local.yaml` exists there, the script passes it to Helm after the default values file, so local values take precedence. If it does not exist, deployment uses the defaults. `/values.local.yaml` is excluded by `.gitignore`; the optional file is not required for the local dummy-credential deployment.

To use local Secret overrides, create that file yourself. The following is only a structure example with dummy values; merge the fields under the shown keys:

```yaml
todoapp:
  secrets:
    SECRET_KEY: "local-dev-only-example-key"
    DB_PASSWORD: "local-dev-only-example-password"
mysql:
  mysql:
    secrets:
      MYSQL_ROOT_PASSWORD: "local-dev-only-example-root-password"
      MYSQL_PASSWORD: "local-dev-only-example-password"
```

The first `mysql` selects the subchart; the second selects its own `mysql:` group. Other Secret keys keep their default values. Keep usernames, database names, and passwords consistent across both charts. Use this optional file only for Secret overrides: configure the namespace in the main values file, because bootstrap reads `$namespace` from that file, not from local overrides. Changing a release namespace is not a migration of existing resources or data.

**Purpose:** verify that the optional local file is ignored before committing it accidentally.

```bash
git check-ignore values.local.yaml
```

**Expected:** `values.local.yaml`. No output/nonzero status means the ignore rule needs checking. Ignore rules do not remove a file that is already tracked; they also do not erase Git history.

For the PR description, state:

> The committed chart values contain dummy credentials intended only for the local learning environment. No real credentials are included in these values files, and these values must not be reused elsewhere. Optional Secret overrides are loaded from an ignored values.local.yaml file.

Only use that declaration after confirming the values are dummy. Previously published real credentials must be replaced/rotated; changing the current files alone does not revoke them or remove old commits.

## Validate the Running Deployment

All commands in this section inspect or wait; they do not deploy or restart workloads.

### Nodes and workload readiness

**Purpose:** verify labels/taints, scheduling, and readiness.

```bash
kubectl --context kind-kind get nodes --show-labels
kubectl --context kind-kind describe nodes -l app=mysql
kubectl --context kind-kind get pods -n mysql-mysql -o wide
kubectl --context kind-kind get pods -n todoapp -o wide
kubectl --context kind-kind rollout status statefulset/mysql -n mysql-mysql --timeout=180s
kubectl --context kind-kind rollout status deployment/todoapp -n todoapp --timeout=180s
helm list --kube-context kind-kind -n todoapp
```

**Expected:** seven Ready nodes; both MySQL workers carry `app=mysql:NoSchedule`. Default MySQL replicas `mysql-0` and `mysql-1` in `mysql-mysql` are ready on different `app=mysql` nodes. Application Pods are ready and prefer `app=todoapp` nodes; this is preferred affinity, not a hard placement requirement. Release `todoapp-release` is `deployed` with chart `todoapp-0.1.0`. Pending Pods suggest scheduling/storage issues; failed rollouts or increasing restarts require investigation. HPA may change the application replica count within its configured bounds.

### Storage, Services, Secrets, and RBAC



**Purpose:** verify resource connections without exposing Secret contents.

```bash
kubectl --context kind-kind get pv todoapp-pv-data
kubectl --context kind-kind get pvc -n todoapp
kubectl --context kind-kind get pvc -n mysql-mysql
kubectl --context kind-kind get svc -n todoapp
kubectl --context kind-kind get svc mysql -n mysql-mysql
kubectl --context kind-kind get configmap mysql-config -n mysql-mysql
kubectl --context kind-kind get secret todoapp-secret -n todoapp
kubectl --context kind-kind get secret mysql-secrets -n mysql-mysql
kubectl --context kind-kind get deployment todoapp -n todoapp \
  -o 'jsonpath={.spec.template.spec.serviceAccountName}{"\n"}'
kubectl --context kind-kind get serviceaccount todoapp-secrets-reader -n todoapp
kubectl --context kind-kind describe role todoapp-secrets-reader -n todoapp
kubectl --context kind-kind describe rolebinding todoapp-secrets-reader-binding -n todoapp
```

**Expected:** `todoapp-pvc-data` is Bound to `todoapp-pv-data`, with default `1Gi` and RWX. MySQL claims `mysql-data-mysql-0` and `mysql-data-mysql-1` are Bound, each `2Gi` and RWO. `todoapp-service` exposes port `80` to container port `8080`; `todoapp-nodeport` uses `30007`; headless Service `mysql` in `mysql-mysql` shows `CLUSTER-IP: None` and port `3306`; ConfigMap `mysql-config` supplies the StatefulSet ConfigMap volume. The named Secrets exist; standard table output shows metadata/counts, not values. Deployment uses `todoapp-secrets-reader`; its Role allows `get`, `watch`, and `list` on Secrets in `todoapp`, and the binding references that Role and ServiceAccount. Missing objects, unbound claims, or mismatched references indicate an incomplete deployment. MySQL readiness alone does not prove application database authentication.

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

Ingress uses class `nginx` and forwards requests to `todoapp-service:80`. HTTP results should be `Health OK`, `Readiness OK`, and status `200`. The application deliberately returns readiness failure for about 30 seconds after server startup. Persistent connection failures require checking controller/Service endpoints and application readiness. After ingress-controller installation, the kind host mappings make `http://localhost/` the ingress access path; an external LoadBalancer address is not required for this check. An Ingress object alone does not serve HTTP: its controller must be installed and ready.

To check the application separately from ingress, use the configured NodePort:

```bash
curl --silent --show-error --output /dev/null --write-out '%{http_code}\n' http://localhost:30007/
curl --fail --silent --show-error http://localhost:30007/api/health
curl --fail --silent --show-error http://localhost:30007/api/ready
```

**Expected:** status `200`, `Health OK`, and `Readiness OK`. If NodePort works but port `80` does not, inspect ingress-controller and routing. NodePort success does not validate ingress or Metrics API.

## Observed Verification Evidence

Observed on **2026-12-21** after the learner deleted the old cluster and explicitly authorized a full `bash bootstrap.sh` run. Bootstrap created a new `kind` cluster and completed with exit code `0`. These results replace the earlier snapshot with missing prerequisites. This documentation-only update reuses that run and its subsequent checks; no commands were rerun for this edit.

| Check | Observed result |
| --- | --- |
| Nodes and taints | All seven nodes became Ready. Both `kind-worker` and `kind-worker2` carry `app=mysql:NoSchedule`. |
| Ingress | Controller Deployment was `1/1` ready; rollout and admission dry-run checks passed. Ingress `todoapp-ingress` uses class `nginx` and publishes address `localhost`. Controller image download took approximately 69 seconds. |
| Metrics | Metrics Server Deployment was `1/1` ready; APIService `v1beta1.metrics.k8s.io` was Available. Both bootstrap readiness waits completed successfully. |
| MySQL | StatefulSet rollout completed. `mysql-0` and `mysql-1` in `mysql-mysql` were `1/1 Running`, with zero restarts. |
| Application | Deployment rollout completed. Pods `todoapp-744497b84c-dpjxc` and `todoapp-744497b84c-nmcg7` were `1/1 Running`, with restart counts 3 and 2. |
| Storage | Application PVC was Bound to `todoapp-pv-data`; both MySQL PVCs were Bound with `2Gi` capacity. |
| Release | `todoapp-release` installed successfully, revision 1, status `deployed`, namespace `todoapp`. |
| HPA and usage | HPA reported CPU `11%/70%`, memory `28%/70%`, and two replicas within bounds `2..5`. `kubectl top pods` returned CPU `17m`/`18m` and memory `74Mi`/`71Mi`. |
| HTTP | `/`, `/api/health`, and `/api/ready` each returned HTTP `200` through both port `80` (ingress) and port `30007` (NodePort). |
| Earlier local validation | Bash syntax, lint of both charts, dependency listing, parsing all 17 rendered resources, and the documented override checks passed before the full deployment. Rendered affinity and tolerations matched the child values. |

The application recovered from startup errors without manual intervention. Previous-container logs identified a temporary MySQL DNS failure and `Table already exists` during migrations. The latter is consistent with both application replicas attempting migrations concurrently. Current readiness does not mean startup was error-free. Waiting for database availability and arranging a single migration run would address these startup concerns; neither change was made during this check.

The earlier absence of ingress, Metrics Server, and taints did not recur during the complete bootstrap run. The exact cause of the earlier incomplete environment remains unknown without its execution log. No load-scaling or application data-writing test was performed. Refresh `output.log` using the command below to capture this successful state; the file was not modified during this documentation update.

## Save Evidence and Submit

**Writes a local file; does not modify cluster resources.** After validation, refresh the resource inventory required by README:

```bash
kubectl --context kind-kind get all,cm,secret,ing -A > output.log
```

**Expected:** a nonempty root `output.log` containing workload, ConfigMap, Secret metadata, and Ingress tables, with healthy workloads and numerical HPA targets. If missing or showing failures, resolve those failures and regenerate it. Do not replace this command with unrestricted Secret YAML/JSON output. The inventory was not regenerated while writing this document.

The repository is a fork of the Mate Academy assignment, as verified in the earlier review. After final review, include the task files, current `output.log`, and `INSTRUCTION.md` in your commit, push the homework branch, create a PR with the changes, and submit its URL on the learning platform. The current changes include staged moves and unstaged edits; include the final versions after review. PR updates and platform submission remain learner actions. No screenshot or prior RBAC exercise is required by this README.

## SUMMARY

1. Start Docker and open a terminal in the repository root. Ensure Python 3 can import PyYAML. Confirm the application and MySQL values agree on credentials and the database address; optionally provide matching Secret overrides in the ignored `values.local.yaml`.
2. Run `bash bootstrap.sh` to deploy or update infrastructure. It creates/reuses kind, prints node labels/taints, applies the MySQL taint, waits for ingress admission, waits for Metrics Server and Metrics API, and installs the chart from `.infrastructure/helm-chart/todoapp/`. The latest complete bootstrap run successfully installed these prerequisites.
3. Run the MySQL rollout check in `mysql-mysql` and the application rollout check in `todoapp`. Continue when both finish successfully.
4. Open `http://localhost/` after ingress becomes ready. Check health/readiness and `kubectl --context kind-kind get hpa -n todoapp`; expect HTTP `200` and numerical CPU/memory metrics. `http://localhost:30007/` can check application access separately while diagnosing ingress.
5. Save `kubectl --context kind-kind get all,cm,secret,ing -A > output.log`, then complete the commit, PR, and platform submission.
