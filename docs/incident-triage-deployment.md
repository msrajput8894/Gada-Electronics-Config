# Incident triage staging deployment

The service is limited to `gada-stage`. Production and pre-production alerts are not routed to it. Its only outbound Internet path is the in-cluster CONNECT proxy, which permits the exact Copilot API and Slack hosts compiled into the proxy and rejects private/reserved destination addresses.

## Before enabling Alertmanager delivery

1. The source change is merged and both images are published. `monitoring/incident-triage/workloads.yaml` pins each workload to its published image digest.
2. In WSL, ensure `kubectl --context default get nodes` succeeds. The secret script intentionally targets that context and fails before writing anything if it is unavailable.
3. Put the Copilot fine-grained token with the Copilot Requests permission at `~/.config/gada/copilot-github-token`, and the Slack bot token with `chat:write` at `~/.config/gada/slack-bot-token`. Set directory/file permissions to `700`/`600`.
4. Run `scripts/create-triage-secrets.sh` from WSL. It creates a random webhook token locally if absent and applies only Kubernetes Secrets to the `monitoring` namespace; it never prints token values. Keep `~/.config/gada/incident-triage-webhook-token` backed up securely so a future rotation can update both sides.
5. Apply the Argo CD Application once: `kubectl --context default apply -f apps/incident-triage.yaml`. Wait for the proxy, PVC, RBAC, network policies, Service, and Deployment to become healthy.
6. Confirm `incident-triage` is ready and verify it through an authenticated staging request before enabling an Alertmanager route. Route changes are a separate rollout step; existing Alertmanager Slack and incident.io configuration remains untouched until then.

The deployment uses a single replica because the daily Copilot request limit and alert deduplication state are stored on its PVC. Keep additional paid Copilot usage disabled. Do not widen `TRIAGE_ALLOWED_NAMESPACES` or route production alerts until staged diagnosis quality, cost limits, and audit retention have been reviewed.
