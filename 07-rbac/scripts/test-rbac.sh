#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[[ $# == 2 ]] || die "Usage: bash $0 /path/to/disposable-lab.kubeconfig CONTEXT"
config=$1
context=$2
[[ -f "$config" ]] || die 'An explicit kubeconfig file is required'
[[ "$context" == kind-* || "$context" == lesson07-local ]] || die 'Use a disposable kind context (kind-*) or the dedicated lesson07-local API'
for cmd in kubectl jq; do command -v "$cmd" >/dev/null || die "$cmd is required"; done
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
ns=lesson07-rbac
other=lesson07-other
sa=lesson07-reader
binding=lesson07-configmap-reader
identity="system:serviceaccount:$ns:$sa"
tmp=$(mktemp -d)
admin=(kubectl --kubeconfig "$config" --context "$context" --request-timeout=10s)
reader=(kubectl --kubeconfig "$tmp/reader.json" --context "$context" --request-timeout=10s)
owned=()
uids=()

cleanup() {
  local rc=$? current i namespace
  set +e
  rm -rf -- "$tmp"
  for i in "${!owned[@]}"; do
    namespace=${owned[i]}
    current=$("${admin[@]}" get namespace "$namespace" --ignore-not-found -o 'jsonpath={.metadata.uid}')
    if [[ $? != 0 ]]; then
      echo "FAIL: cleanup could not verify namespace $namespace" >&2
      rc=1
    elif [[ -n "$current" && "$current" == "${uids[i]}" ]]; then
      "${admin[@]}" delete namespace "$namespace" --wait=false || rc=1
      "${admin[@]}" wait --for=delete "namespace/$namespace" --timeout=45s || rc=1
    elif [[ -n "$current" ]]; then
      echo "FAIL: cleanup skipped $namespace because its UID changed" >&2
      rc=1
    fi
  done
  if (( rc == 0 )); then echo 'PASS cleanup: both test namespaces removed'; fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Inspect only the declared context before making any API request. Never reuse the admin identity for assertions.
"${admin[@]}" config view --minify --flatten --raw -o json |
  jq -e --arg context "$context" '
    select((.contexts | length) == 1 and (.clusters | length) == 1 and .contexts[0].name == $context)
    | .clusters[0].cluster as $c
    | select(($c.server | test("^https://127[.]0[.]0[.]1:[0-9]+$")) and
             (($c["certificate-authority-data"] // "") | length > 0) and
             ($c["insecure-skip-tls-verify"] != true) and
             ($c["proxy-url"] == null) and
             ($c["tls-server-name"] == null))
    | {apiVersion:"v1",kind:"Config",clusters,contexts: [.contexts[0] | .context.user = "lesson07-reader"], "current-context":$context}
  ' >"$tmp/cluster.json" || die 'Context must use a verified loopback HTTPS API and an embedded CA; no custom proxy or TLS override'
# A loopback address alone cannot distinguish a local cluster from a tunnel. The operator must only supply the disposable lab kubeconfig.
"${admin[@]}" version
for namespace in "$ns" "$other"; do
  existing=$("${admin[@]}" get namespace "$namespace" --ignore-not-found -o name)
  [[ -z "$existing" ]] || die "Namespace $namespace already exists; refusing to touch it"
done
for namespace in "$ns" "$other"; do
  uid=$("${admin[@]}" create namespace "$namespace" -o 'jsonpath={.metadata.uid}')
  [[ -n "$uid" ]] || die "Missing UID for newly created $namespace"
  owned+=("$namespace")
  uids+=("$uid")
done
"${admin[@]}" apply -f "$root/manifests/fixtures.yaml" -f "$root/manifests/role.yaml"
"${admin[@]}" -n "$ns" create token "$sa" --duration=10m >"$tmp/token"
jq --rawfile token "$tmp/token" '.users = [{name:"lesson07-reader",user:{token:($token | rtrimstr("\n"))}}]' "$tmp/cluster.json" >"$tmp/reader.json"
rm -f -- "$tmp/token"

denied() {
  local name=$1 verb=$2 resource=$3 where=$4
  shift 4
  local err="$tmp/deny.log"
  if "${reader[@]}" -n "$where" "$@" >"$err" 2>&1; then
    die "$name unexpectedly succeeded (response suppressed)"
  fi
  if ! grep -Fq '(Forbidden)' "$err" ||
     ! grep -Fq "User \"$identity\" cannot $verb resource \"$resource\"" "$err" ||
     ! grep -Fq "namespace \"$where\"" "$err"; then
    die "$name failed, but not with the expected RBAC HTTP 403 for $identity"
  fi
  printf 'PASS %s: Forbidden (%s %s in %s)\n' "$name" "$verb" "$resource" "$where"
}

denied before-binding get configmaps "$ns" get configmap lesson07-settings
"${admin[@]}" apply -f "$root/manifests/binding.yaml"
# Allow a short window for the API server's authorization cache to observe the binding.
value=
for ((i=0; i<20; i++)); do
  if value=$("${reader[@]}" -n "$ns" get cm lesson07-settings -o 'jsonpath={.data.message}' 2>"$tmp/allow.log"); then break; fi
  sleep 0.5
done
[[ "$value" == lesson07-public-fixture ]] || die 'allowed get did not return the expected fixture'
echo 'PASS allowed get: returned expected ConfigMap value'
names=$("${reader[@]}" -n "$ns" get cm -o name)
grep -Fxq 'configmap/lesson07-settings' <<<"$names" || die 'allowed list did not include the fixture'
echo 'PASS allowed list: returned fixture'
denied secret-read get secrets "$ns" get secret lesson07-synthetic -o name
denied cross-namespace get configmaps "$other" get cm lesson07-settings -o name
denied configmap-write patch configmaps "$ns" patch cm lesson07-settings --type merge --dry-run=server -p '{"data":{"message":"should-not-write"}}'
