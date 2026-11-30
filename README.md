# Gada-Electronics-Config

## Application monitoring

The `Gada checkout health` Grafana dashboard shows failed checkout attempts by reason, request p95 latency, and ready app pods for each environment. `GadaCheckoutFailuresHigh` warns when at least five non-empty-cart checkout failures occur in five minutes for two minutes; existing alerts cover slow requests and app availability. Review failure reasons in the dashboard before investigating app logs or inventory changes.

## Distributed tracing

The `tracing` Argo CD application deploys a single-replica OpenTelemetry Collector and Grafana Tempo in the `monitoring` namespace. The app chart exports OTLP gRPC traces to the collector, which forwards them to Tempo; Grafana discovers the Tempo datasource from its labeled ConfigMap. HTTP, Express, and MongoDB spans are enabled by the app instrumentation.

Tempo uses a 2 GiB local PVC and retains blocks for 72 hours. This is a small, single-node demo setup: traces are lost with the cluster disk, and the capacity and retention are not an SLO-grade or highly available tracing store. No instance root volume is resized.