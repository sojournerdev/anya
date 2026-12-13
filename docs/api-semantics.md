# API Semantics

The [OpenAPI contract](../api/openapi.yaml) defines the HTTP interface. This guide explains cross-cutting behavior and compatibility expectations that are clearer in prose.

## Snapshot lifecycle

Anya publishes a snapshot only after validating a provider observation. A failed observation does not replace the last published snapshot. The agent rejects duplicate or older sequence numbers.

`captured_at` is the timestamp assigned to an observation by its provider. `published_at` is when Anya accepted that observation. Snapshot availability is based on age since `published_at`, up to `AGENT_MAX_STATE_AGE`. It does not establish a separate age for each underlying measurement.

## Availability and validation status

`availability: available` means a validated snapshot is within the configured age limit. The `health` field is currently a baseline validation result: a valid snapshot is reported as `healthy`. It is not a hardware diagnosis or a workload-suitability assessment. `/healthz` reports process liveness; `/readyz` reports whether a snapshot is available. The [OpenAPI contract](../api/openapi.yaml) defines the response fields.

## Compatibility

The state endpoint is versioned under `/v1`. Consumers must tolerate additional response fields and handle health values they do not recognize. Changes to paths, status codes, required fields, or field meaning require API contract review. The OpenAPI `info.version` identifies the contract version, not the application build version.

## Security boundary

The API does not provide authentication or authorization. Restrict network access to trusted clients; see the [Security Notes](security.md) for the application and container security boundary.
