# Gada-Electronics-Config

## Application monitoring

The `Gada checkout health` Grafana dashboard shows failed checkout attempts by reason, request p95 latency, and ready app pods for each environment. `GadaCheckoutFailuresHigh` warns when at least five non-empty-cart checkout failures occur in five minutes for two minutes; existing alerts cover slow requests and app availability. Review failure reasons in the dashboard before investigating app logs or inventory changes.

## Distributed tracing

The `tracing` Argo CD application deploys a single-replica OpenTelemetry Collector and Grafana Tempo in the `monitoring` namespace. The app chart exports OTLP gRPC traces to the collector, which forwards them to Tempo; Grafana discovers the Tempo datasource from its labeled ConfigMap. HTTP, Express, and MongoDB spans are enabled by the app instrumentation.

Tempo uses a 2 GiB local PVC and retains blocks for 72 hours. This is a small, single-node demo setup: traces are lost with the cluster disk, and the capacity and retention are not an SLO-grade or highly available tracing store. No instance root volume is resized.

## Prometheus retention and paging

Prometheus is configured for 35 days of retention on a 20 GiB PVC, with an 18 GB TSDB size ceiling. This is a capacity-limited demo setup on the existing 30 GiB host disk; it is not a guarantee of 30 days of queryable data. `PrometheusVolumeLowSpace` and the host-root disk alerts warn before storage pressure becomes critical. Check the actual oldest sample in Prometheus (`time() - prometheus_tsdb_lowest_timestamp_seconds`) before treating a 30-day SLO as measurable.

Warnings and critical alerts continue to post to Slack. Critical alerts are also sent to incident.io through an Alertmanager alert source. Configure the incident.io alert source's routes and escalation policy to determine who is paged and how escalation occurs. Alertmanager sends both notifications without waiting for Slack acknowledgement.

Create a **Prometheus Alertmanager** alert source in incident.io. Store its source URL and token in these local files (never commit their contents):

```text
~/.config/gada/incidents-io-url
~/.config/gada/incidents-io-token
```

Run `scripts/create-secrets.sh` to create the `alertmanager-incidents-io` Kubernetes Secret. The script reads the URL and token from those files; override their locations with `INCIDENTS_IO_URL_FILE` and `INCIDENTS_IO_TOKEN_FILE`. If either file is missing, the script creates a placeholder Secret so Alertmanager can start, but incident.io notifications will not work until the real values are supplied and the Secret is replaced.

After supplying the real values, replace any placeholder Secret and restart Alertmanager so it reads the updated credentials:

```sh
kubectl -n monitoring delete secret alertmanager-incidents-io
scripts/create-secrets.sh
kubectl -n monitoring delete pod alertmanager-monitoring-kube-prometheus-alertmanager-0
```

Then send a test critical alert through Alertmanager and verify that it appears in incident.io and follows the configured on-call escalation policy.
