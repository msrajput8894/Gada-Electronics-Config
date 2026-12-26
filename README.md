# Gada-Electronics-Config

## Application monitoring

The `Gada checkout health` Grafana dashboard shows failed checkout attempts by reason, request p95 latency, and ready app pods for each environment. `GadaCheckoutFailuresHigh` warns when at least five non-empty-cart checkout failures occur in five minutes for two minutes; existing alerts cover slow requests and app availability. Review failure reasons in the dashboard before investigating app logs or inventory changes.

## Distributed tracing

The `tracing` Argo CD application deploys a single-replica OpenTelemetry Collector and Grafana Tempo in the `monitoring` namespace. The app chart exports OTLP gRPC traces to the collector, which forwards them to Tempo; Grafana discovers the Tempo datasource from its labeled ConfigMap. HTTP, Express, and MongoDB spans are enabled by the app instrumentation.

Tempo uses a 2 GiB local PVC and retains blocks for 72 hours. This is a small, single-node demo setup: traces are lost with the cluster disk, and the capacity and retention are not an SLO-grade or highly available tracing store. No instance root volume is resized.
=======
## Prometheus retention and paging

Prometheus is configured for 35 days of retention on a 20 GiB PVC, with an 18 GB TSDB size ceiling. This is a capacity-limited demo setup on the existing 30 GiB host disk; it is not a guarantee of 30 days of queryable data. `PrometheusVolumeLowSpace` and the host-root disk alerts warn before storage pressure becomes critical. Check the actual oldest sample in Prometheus (`time() - prometheus_tsdb_lowest_timestamp_seconds`) before treating a 30-day SLO as measurable.

Warnings and critical alerts continue to post to Slack. Critical alerts are also sent to incidents.io; its alert source routes and escalation policy determine who is paged and how escalation occurs. Alertmanager sends both notifications without waiting for Slack acknowledgement.

Create a **Prometheus Alertmanager** alert source in incidents.io. Copy the source URL and token into local files:

```text
~/.config/gada/incidents-io-url
~/.config/gada/incidents-io-token
```

Then run `scripts/create-secrets.sh`. The script stores both values in the `alertmanager-incidents-io` Kubernetes Secret and does not commit them to Git. The URL and token files can also be selected with `INCIDENTS_IO_URL_FILE` and `INCIDENTS_IO_TOKEN_FILE`.

After creating the Secret, configure an incidents.io team/service route and escalation policy, then fire a test critical alert through Alertmanager. Verify the alert appears in incidents.io and that on-call paging follows the configured escalation policy. Restart the Alertmanager pods if newly created Secret files are not picked up.
