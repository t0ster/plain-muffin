#!/usr/bin/env bash
set -euo pipefail
server=${KUBE_SERVER:-https://100.71.37.20:6550}
ns=plain-muffin
token=$(kubectl -n "$ns" get secret ci-deployer-token -o jsonpath='{.data.token}' | base64 --decode)
ca=$(kubectl -n "$ns" get secret ci-deployer-token -o jsonpath='{.data.ca\.crt}')
[ -n "$token" ] && [ -n "$ca" ] || { echo "ci-deployer-token not populated yet" >&2; exit 1; }

cat <<YAML
apiVersion: v1
kind: Config
clusters:
  - name: oracle-k3d-dev
    cluster:
      server: $server
      certificate-authority-data: $ca
users:
  - name: ci-deployer
    user:
      token: $token
contexts:
  - name: ci-deployer@oracle-k3d-dev
    context:
      cluster: oracle-k3d-dev
      user: ci-deployer
      namespace: $ns
current-context: ci-deployer@oracle-k3d-dev
YAML
