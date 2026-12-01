# Gada-Electronics-Config

## Application monitoring

The `Gada checkout health` Grafana dashboard shows failed checkout attempts by reason, request p95 latency, and ready app pods for each environment. `GadaCheckoutFailuresHigh` warns when at least five non-empty-cart checkout failures occur in five minutes for two minutes; existing alerts cover slow requests and app availability. Review failure reasons in the dashboard before investigating app logs or inventory changes.

## Distributed tracing

The `tracing` Argo CD application deploys a single-replica OpenTelemetry Collector and Grafana Tempo in the `monitoring` namespace. The app chart exports OTLP gRPC traces to the collector, which forwards them to Tempo; Grafana discovers the Tempo datasource from its labeled ConfigMap. HTTP, Express, and MongoDB spans are enabled by the app instrumentation.

Tempo uses a 2 GiB local PVC and retains blocks for 72 hours. This is a small, single-node demo setup: traces are lost with the cluster disk, and the capacity and retention are not an SLO-grade or highly available tracing store. No instance root volume is resized.
=======
## Prometheus retention and paging

Prometheus is configured for 35 days of retention on a 20 GiB PVC, with an 18 GB TSDB size ceiling. This is a capacity-limited demo setup on the existing 30 GiB host disk; it is not a guarantee of 30 days of queryable data. `PrometheusVolumeLowSpace` and the host-root disk alerts warn before storage pressure becomes critical. Check the actual oldest sample in Prometheus (`time() - prometheus_tsdb_lowest_timestamp_seconds`) before treating a 30-day SLO as measurable.

Warnings and critical alerts continue to post to Slack. Critical alerts are also sent to PagerDuty; PagerDuty's own escalation policy should page the primary on-call first and escalate to the next responder if unacknowledged. Alertmanager sends both notifications without waiting for Slack acknowledgement.

Create a PagerDuty service using an Events API v2 integration, then configure its escalation policy and on-call schedule in PagerDuty. Store the integration key locally at `~/.config/gada/pagerduty-routing-key` before running `scripts/create-secrets.sh`, or set `PAGERDUTY_ROUTING_KEY_FILE`. The key is stored in the `alertmanager-pagerduty` Kubernetes Secret and is not committed to Git. If the bootstrap script reports that the key is missing, update the Secret after placing the file:

```sh
tr -d '\r\n' < "${PAGERDUTY_ROUTING_KEY_FILE:-$HOME/.config/gada/pagerduty-routing-key}" \
  | kubectl -n monitoring create secret generic alertmanager-pagerduty \
      --from-file=routing-key=/dev/stdin --dry-run=client -o yaml \
  | kubectl apply -f -
```

After updating the Secret, verify Alertmanager can read the mounted key and send a test critical alert before relying on paging. Restart the Alertmanager pods if the new key is not picked up.
