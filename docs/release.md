# Build and Image Distribution

## Scope

This document is the source of truth for Anya image builds, GitHub Container Registry distribution, image tags, and release maturity.

The project is in early development. Published images are development artifacts, not stable releases. API behavior, configuration, image contents, and Kubernetes resources may change without compatibility guarantees.

## Development Images

The image repository is:

```text
ghcr.io/sojournerdev/anya
```

GitHub Actions publishes both tags after required CI validation succeeds on pushes to `main`:

```text
ghcr.io/sojournerdev/anya:main
ghcr.io/sojournerdev/anya:sha-<commit>
```

- `main` is a moving tag for the newest successful development build.
- `sha-<commit>` identifies the source commit used to build a specific image.

Use `main` for disposable development environments. Use `sha-<commit>` for repeatable testing, issue reports, and rollback. Neither tag represents a stable release.

The image is currently published for `linux/amd64`.

## Kubernetes Integration Test

Kustomize resources under `deploy/k8s/` are used by the Kind + Mokka integration test described in the [Development Guide](development.md). They are test fixtures, not a supported user deployment interface. Mokka's Helm chart is installed by the test workflow; Anya does not currently ship a Helm chart.

## Future Versioned Releases

Semantic version tags will be introduced when the API and image contracts are mature enough to support compatibility guarantees. Until then, the project does not publish stable semantic releases or maintain a promotion history.

## Supply-Chain Limitations

The repository currently does not generate or verify:

- Image signatures
- SBOMs
- Build provenance attestations
- Registry image-scan reports
- Generated release notes
- Cross-version Kubernetes, NVIDIA driver, runtime, or device-plugin compatibility reports
