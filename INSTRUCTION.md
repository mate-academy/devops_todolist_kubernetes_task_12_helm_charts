How to validate the changes

# Create the kind cluster
From the repository root, run:

kind create cluster --config cluster.yml

# Expected result:
Set kubectl context to "kind-kind"
You can now use your cluster with:
kubectl cluster-info --context kind-kind

# To get labels and taints you can use:

kubectl get nodes --show-labels
kubectl get nodes -o custom-columns=NAME:.metadata.name,TAINTS:.spec.taints

# Expected result:
You'll se a list of nodes and their taints and labels to right. app=mysql and app=todoapp labels must be there

Use taint command only for nodes with app=mysql label
# To tint your node you can use this command:

kubectl taint nodes <mysql-node-name> app=mysql:NoSchedule

# Expected result:
Nodes must have taints now
kind-worker         [map[effect:NoSchedule key:app value:mysql]]
kind-worker2         [map[effect:NoSchedule key:app value:mysql]]

helm install todoapp helm-chart/todoapp/

kubectl get pods -A

helm upgrade todoapp helm-chart/todoapp --dry-run
show all rendered charts

helm history todoapp
REVISION        UPDATED                         STATUS          CHART           APP VERSION     DESCRIPTION
1               Mon Dec  7 20:19:19 2026        superseded      todoapp-0.1.0   1.16.0          Install complete
2               Mon Dec  7 20:22:03 2026        deployed        todoapp-0.1.0   1.16.0          Upgrade complete



# To check our reader we need to connect to one of the pods:
kubectl get pods -n todoapp
kubectl exec <pod-name> -it -n todoapp -- sh

# Run:
SERVICEACCOUNT=/var/run/secrets/kubernetes.io/serviceaccount
APISERVER=https://kubernetes.default.svc
TOKEN=$(cat ${SERVICEACCOUNT}/token)
CACERT=${SERVICEACCOUNT}/ca.crt
curl --cacert ${CACERT} --header "Authorization: Bearer ${TOKEN}" -X GET ${APISERVER}/api/v1/namespaces/todoapp/secrets
