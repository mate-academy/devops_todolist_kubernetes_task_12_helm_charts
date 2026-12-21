#!/bin/bash

set -e

trap 'printf "Bootstrap failed at line %s (exit code %s)\n" "$LINENO" "$?" >&2' ERR

# Check the namespace parser dependency before changing infrastructure.
if ! python3 -c 'import yaml' >/dev/null 2>&1; then
  echo "Python 3 with PyYAML is required. Install it before running bootstrap." >&2
  exit 1
fi

# Run this script from the project root.
kind_cluster_names="$(kind get clusters)"

if ! printf '%s\n' "$kind_cluster_names" | grep -Fxq 'kind'; then
    kind create cluster --name kind --config cluster.yml --wait 120s

    kubectl config use-context kind-kind
    kubectl cluster-info

fi

kubectl --context kind-kind wait \
  --for=condition=Ready nodes --all --timeout=120s

# taints
kubectl --context kind-kind get nodes --show-labels
kubectl --context kind-kind describe nodes -l app=mysql

echo "Applying MySQL node taints..."
kubectl --context kind-kind taint nodes \
  -l app=mysql app=mysql:NoSchedule --overwrite

# Install the Ingress Controller.
kubectl --context kind-kind apply \
  -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

echo "Installing Ingress Controller..."

# Configure controller scheduling after creating the Deployment.
kubectl --context kind-kind patch deployment ingress-nginx-controller \
  -n ingress-nginx \
  --type=merge \
  -p '{"spec":{"template":{"spec":{"nodeSelector":{"kubernetes.io/os":"linux","ingress-ready":"true"}}}}}'


# Wait for the controller Deployment to become ready.
kubectl --context kind-kind rollout status \
  deployment/ingress-nginx-controller \
  -n ingress-nginx --timeout=180s

echo "Waiting for the admission webhook to become ready..."

deadline=$((SECONDS + 120))

while true; do
  if webhook_result=$(kubectl --context kind-kind create ingress \
    webhook-readiness-check \
    --namespace ingress-nginx \
    --class=nginx \
    --rule='bootstrap-check.invalid/=ingress-nginx-controller:80' \
    --dry-run=server \
    --request-timeout=15s 2>&1); then

    echo "Admission webhook is ready."
    break
  fi

  if (( SECONDS >= deadline )); then
    echo "Error: timed out waiting for the admission webhook." >&2
    printf '%s\n' "$webhook_result" >&2
    exit 1
  fi

  echo "Webhook is not ready yet. Retrying in 3 seconds..."
  sleep 3
done

echo "Installing Metrics Server..."

# Install Metrics Server.
kubectl --context kind-kind apply -f metricsServer.yml

# Wait for the Metrics Server Deployment to become ready.
kubectl --context kind-kind rollout status \
  deployment/metrics-server \
  --namespace kube-system \
  --timeout=180s

# Wait for the Metrics API to become available.
kubectl --context kind-kind wait \
  --for=condition=Available \
  apiservice/v1beta1.metrics.k8s.io \
  --timeout=120s


chart_dir=".infrastructure/helm-chart/todoapp"
values_file="$chart_dir/values.yaml"

# Read the application namespace from the chart values.
namespace="$(
  python3 -c '
import sys
import yaml

with open(sys.argv[1], encoding="utf-8") as stream:
    values = yaml.safe_load(stream)

namespace = values["todoapp"]["namespace"]

if not isinstance(namespace, str) or not namespace.strip():
    raise SystemExit("todoapp.namespace must be a non-empty string")

print(namespace)
' "$values_file"
)"

# Load the default values first.
values_args=(--values "$values_file")

# Load optional local overrides after the defaults.
if [[ -f values.local.yaml ]]; then
  echo "Loading local values..."
  values_args+=(--values values.local.yaml)
fi

helm upgrade --install todoapp-release "$chart_dir" \
  --kube-context kind-kind \
  "${values_args[@]}" \
  --namespace "$namespace" \
  --create-namespace

