# Development

This guide covers local development commands and test workflows. Contribution rules and general requirements are in [CONTRIBUTING.md](../CONTRIBUTING.md).

## Requirements

For container commands, install [Docker Engine with Buildx](https://docs.docker.com/engine/). The integration test also needs `kubectl`, `curl`, and `jq`; Make installs the pinned Kind and Helm tools automatically. See [CONTRIBUTING.md](../CONTRIBUTING.md) for general requirements.

## Local development

Run Anya locally with replay data:

```sh
make dev-run
```

Make development commands use the `replay` provider by default. Replay uses built-in sample observations and needs no GPU, NVIDIA drivers, or Kubernetes.

For interactive container testing, run `make dev-container-run`. The API is available at `http://localhost:8080`; set `DEV_PORT` to use another local port. Run `make dev-container-smoke` for a short container and API check.

## GPU data sources

Set `AGENT_PROVIDER` to choose how Anya gets GPU data when you run it directly:

- `replay` uses built-in sample data. Use it for local development and repeatable checks.
- `nvml` reads the first available NVIDIA GPU through the NVIDIA Management Library (NVML). It requires Linux and NVIDIA drivers. Anya uses it by default when `AGENT_PROVIDER` is unset.
- `fake` is only used in unit tests; it cannot be selected at runtime.

Make development commands use `replay` by default. Set `DEV_PROVIDER` to use another source, for example `make dev-run DEV_PROVIDER=nvml`.

## Tests and checks

Run one package's tests with `go test ./internal/agent`. Run all unit tests with `make test`; use `make race` for changes involving concurrency. Run the repository checks with `make ci`. The integration test below is a separate check.

## Integration test

Run the Kubernetes integration test with:

```sh
make nvml-integration-test
```

It creates or reuses a local Kubernetes cluster named `kind-anya`, installs NVIDIA Mokka to simulate NVML, builds Anya's image, and starts it in the cluster. Then it checks that Anya starts and responds to API requests. No physical GPU is needed, and the image is not published.

Use only a disposable Kind cluster (Kind runs Kubernetes locally). The test leaves the cluster running so you can inspect it; `make kind-down` removes it. A reused cluster must use Kubernetes 1.37.0. The test uses Kind v0.33.0 and Mokka chart 0.9.0; update these pins deliberately and validate the integration test when changing them.

Mokka simulates GPU state. This test checks NVML loading and Kubernetes injection; it does not test CUDA workloads, physical drivers, or performance.

## API documentation

The [`openapi.yaml`](../api/openapi.yaml) file defines Anya's HTTP API. Run `make openapi-check` to validate it. To generate and open a local HTML reference:

```sh
make openapi-docs
open .generated/api/index.html
```

Generation requires Docker.

