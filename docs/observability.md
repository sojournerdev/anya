# Observability Notes

## Purpose

This guide describes the operational signals Anya exposes today and provides operator monitoring guidance. API snapshot and availability semantics are documented in [API Semantics](api-semantics.md).

## Current Signals

The current build provides:

- Kubernetes liveness through `/healthz`.
- Kubernetes readiness through `/readyz`.
- State publication time through `published_at`.
- Refresh failure messages in process logs.
- Pod restart and rollout status through Kubernetes.

## Configuration

`AGENT_REFRESH_INTERVAL` controls how often Anya requests an observation. `AGENT_MAX_STATE_AGE` sets the maximum age of the published snapshot. These settings govern snapshot availability; they do not provide per-measurement freshness. See [API Semantics](api-semantics.md) for the exact contract.

## Logs

Refresh failures are logged.

## Operator Monitoring

The repository does not ship dashboards, alert rules, or monitoring integrations. Operators may monitor the following conditions using their own Kubernetes and logging systems:

- Unready pods.
- State age exceeding the configured limit.
- Repeated refresh failures.
- Restart loops.
- Failed image pulls.
- Failed rollouts.
- Provider initialization failures.

Thresholds and objectives are operator-defined; no availability or alerting objective is currently established by the repository.

