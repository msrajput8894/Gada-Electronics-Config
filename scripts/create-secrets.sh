#!/usr/bin/env bash
# Creates each environment's namespace and gada-secrets if they do not exist yet.
# Safe to re-run: existing secrets are left alone.
set -euo pipefail

for env in stage preprod prod; do
  ns="gada-$env"
  kubectl get namespace "$ns" >/dev/null 2>&1 || kubectl create namespace "$ns"
  if kubectl -n "$ns" get secret gada-secrets >/dev/null 2>&1; then
    echo "$ns: gada-secrets already exists, leaving it alone"
    continue
  fi
  kubectl -n "$ns" create secret generic gada-secrets \
    --from-literal=mongo-root-password="$(openssl rand -hex 16)" \
    --from-literal=jwt-secret="$(openssl rand -hex 32)" \
    --from-literal=admin-password="$(openssl rand -hex 12)"
  echo "$ns: created gada-secrets"
done

kubectl get namespace monitoring >/dev/null 2>&1 || kubectl create namespace monitoring
if ! kubectl -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  kubectl -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin \
    --from-literal=admin-password="$(openssl rand -base64 18 | tr -d '=+/')"
fi

# Alertmanager's Slack webhook. The URL lives in a local file, never in Git:
#   ~/.config/gada/slack-webhook   (override with SLACK_WEBHOOK_FILE)
if ! kubectl -n monitoring get secret alertmanager-slack >/dev/null 2>&1; then
  webhook_file="${SLACK_WEBHOOK_FILE:-$HOME/.config/gada/slack-webhook}"
  if [ -s "$webhook_file" ]; then
    kubectl -n monitoring create secret generic alertmanager-slack \
      --from-literal=url="$(tr -d '\n' < "$webhook_file")"
    echo "monitoring: created alertmanager-slack"
  else
    echo "WARNING: no Slack webhook at $webhook_file; alerts will not be delivered" >&2
    # Alertmanager mounts this secret, so create an empty-valued one to let it start.
    kubectl -n monitoring create secret generic alertmanager-slack --from-literal=url="http://localhost/unconfigured"
  fi
fi

# incident.io Prometheus Alertmanager source. Keep both values in local files, never in Git:
#   ~/.config/gada/incidents-io-url
#   ~/.config/gada/incidents-io-token
# Overrides: INCIDENTS_IO_URL_FILE and INCIDENTS_IO_TOKEN_FILE
if ! kubectl -n monitoring get secret alertmanager-incidents-io >/dev/null 2>&1; then
  url_file="${INCIDENTS_IO_URL_FILE:-$HOME/.config/gada/incidents-io-url}"
  token_file="${INCIDENTS_IO_TOKEN_FILE:-$HOME/.config/gada/incidents-io-token}"
  if [ -s "$url_file" ] && [ -s "$token_file" ]; then
    kubectl -n monitoring create secret generic alertmanager-incidents-io \
      --from-file=url="$url_file" \
      --from-file=token="$token_file"
    echo "monitoring: created alertmanager-incidents-io"
  else
    echo "WARNING: incidents.io URL/token files are missing; critical pages will not reach incidents.io" >&2
    kubectl -n monitoring create secret generic alertmanager-incidents-io \
      --from-literal=url="http://localhost/unconfigured" \
      --from-literal=token="unconfigured"
  fi
fi

# Password for the synthetic monitor's customer account (same value in every environment).
if ! kubectl -n monitoring get secret synthetic-monitor >/dev/null 2>&1; then
  kubectl -n monitoring create secret generic synthetic-monitor \
    --from-literal=password="$(openssl rand -hex 16)"
  echo "monitoring: created synthetic-monitor"
fi
