#!/usr/bin/env bash
set -euo pipefail

context="${KUBE_CONTEXT:-default}"
config_dir="${GADA_CONFIG_DIR:-$HOME/.config/gada}"
copilot_file="${COPILOT_GITHUB_TOKEN_FILE:-$config_dir/copilot-github-token}"
slack_file="${SLACK_BOT_TOKEN_FILE:-$config_dir/slack-bot-token}"
webhook_file="${TRIAGE_WEBHOOK_TOKEN_FILE:-$config_dir/incident-triage-webhook-token}"

for file in "$copilot_file" "$slack_file"; do
  if [ ! -s "$file" ]; then
    echo "Required credential file is missing or empty: $file" >&2
    exit 1
  fi
done

if [ -e "$webhook_file" ] && [ ! -s "$webhook_file" ]; then
  echo "Webhook token file exists but is empty: $webhook_file" >&2
  exit 1
fi

umask 077
mkdir -p "$(dirname "$webhook_file")"
if [ ! -e "$webhook_file" ]; then
  openssl rand -hex 32 | tr -d '\n' > "$webhook_file"
fi
chmod 600 "$webhook_file"

kubectl --context "$context" get nodes -o name >/dev/null
kubectl --context "$context" -n monitoring create secret generic incident-triage-runtime \
  --from-file=copilot-github-token="$copilot_file" \
  --from-file=slack-bot-token="$slack_file" \
  --dry-run=client --save-config -o yaml |
  kubectl --context "$context" apply -f -
kubectl --context "$context" -n monitoring create secret generic incident-triage-webhook \
  --from-file=token="$webhook_file" \
  --dry-run=client --save-config -o yaml |
  kubectl --context "$context" apply -f -

echo "Incident triage secrets created or updated in context '$context'."
