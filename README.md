<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/anya-logo-on-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/anya-logo-on-light.svg">
    <img src="docs/assets/anya-logo-on-light.svg" alt="Anya logo" width="206" height="72">
  </picture>
</p>

<p align="center">A read-only HTTP API for NVIDIA GPU identity and snapshot status</p>

<p align="center">
  <a href="https://github.com/sojournerdev/anya/actions/workflows/ci.yml"><img src="https://github.com/sojournerdev/anya/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a>
  <a href="https://github.com/sojournerdev/anya/blob/main/LICENSE"><img src="https://img.shields.io/github/license/sojournerdev/anya" alt="MIT license"></a>
  <a href="https://www.openapis.org/"><img src="https://img.shields.io/badge/OpenAPI-3.2.1-6BA539?logo=openapiinitiative" alt="OpenAPI 3.2.1"></a>
  <a href="https://go.dev/"><img src="https://img.shields.io/github/go-mod/go-version/sojournerdev/anya" alt="Go version"></a>
</p>

Anya is a Linux node agent that serves a read-only HTTP API for NVIDIA GPU identity and validated snapshot state.

Today, it reads the first available NVIDIA GPU through NVML. Applications can use Anya instead of integrating NVML directly, while deciding for themselves whether an observation is recent enough and suitable for their workload.

> [!WARNING]
> **Early development:** Anya is not production-ready. APIs, configuration, and
> deployment behavior may change without notice. Use only for development and
> testing.

## Current scope

- Reports whether a validated snapshot is available within the configured age limit.
- Provides process liveness and snapshot-readiness probes.
- Reports `healthy` when a snapshot passes baseline validation; this is not a hardware diagnosis.
- Does not expose utilization, memory, or thermal measurements, per-fact timestamps, or aggregated device data.
- The Kind + Mokka setup tests integration; it is not a supported deployment.

## Product boundaries

Anya reports observations, not decisions. Consumers set their own policies for data age, hardware health, and workload suitability. Anya does not schedule workloads, manage GPU settings, or provide long-term telemetry. It complements rather than replaces [NVIDIA DCGM](https://developer.nvidia.com/dcgm), which provides broader GPU management, monitoring, and diagnostics.

## Roadmap

- [x] Publish validated GPU identity and snapshot metadata through a read-only API
- [x] Support deterministic replay and container-based development
- [x] Exercise the NVML/Kubernetes path in Kind with Mokka
- [x] Add GitHub Actions quality checks
- [x] Define and publish the OpenAPI contract
- [ ] Expose selected GPU facts with explicit status, units, source, and timing
- [ ] Model GPU and partition identity with explicit entity scope
- [ ] Improve structured logs and operational signals
- [ ] Validate on physical NVIDIA GPU nodes
- [ ] Establish release and promotion practices

## Documentation

| Document | Audience | Purpose |
| --- | --- | --- |
| [API Contract](api/openapi.yaml) | API consumers and tooling | Machine-readable HTTP paths, schemas, and responses. |
| [API Semantics](docs/api-semantics.md) | API consumers | Snapshot publication, availability, validation, and compatibility behavior. |
| [Development Guide](docs/development.md) | Contributors | Local development, smoke testing, and Kind + Mokka integration testing. |
| [Build and Image Distribution](docs/release.md) | Contributors | Image build, registry distribution, tags, and release maturity. |
| [Security Notes](docs/security.md) | Contributors and security reviewers | Application, container, and Kubernetes security boundaries. |
| [Observability Notes](docs/observability.md) | Operators and contributors | Current operational signals and monitoring limitations. |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md)

## License

[MIT License](LICENSE)
