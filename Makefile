.DEFAULT_GOAL := help

# Toolchain configuration
TOOLS_DIR := .tools
TOOL_OS := $(shell go env GOOS)
TOOL_ARCH := $(shell go env GOARCH)

GOVULNCHECK_VERSION := v1.9.0
GOLANGCI_LINT_VERSION := v2.15.0
KIN_OPENAPI_VERSION := v0.153.0
KIND_VERSION := v0.33.0
HELM_VERSION := v3.22.2

GOVULNCHECK := $(TOOLS_DIR)/govulncheck-$(GOVULNCHECK_VERSION)-$(TOOL_OS)-$(TOOL_ARCH)
GOLANGCI_LINT := $(TOOLS_DIR)/golangci-lint-$(GOLANGCI_LINT_VERSION)-$(TOOL_OS)-$(TOOL_ARCH)
KIN_OPENAPI := $(TOOLS_DIR)/kin-openapi-$(KIN_OPENAPI_VERSION)-$(TOOL_OS)-$(TOOL_ARCH)
KIND_TOOL := $(TOOLS_DIR)/kind-$(KIND_VERSION)-$(TOOL_OS)-$(TOOL_ARCH).bin
HELM_TOOL := $(TOOLS_DIR)/helm-$(HELM_VERSION)-$(TOOL_OS)-$(TOOL_ARCH).bin

# OpenAPI configuration
OPENAPI_SPEC := api/openapi.yaml
OPENAPI_DOCS_DIR ?= .generated/api
REDOCLY_VERSION := 2.83.0

# Shared container configuration
GIT_COMMIT := $(shell git rev-parse HEAD 2>/dev/null)
CONTAINER_IMAGE ?= anya:dev
CONTAINER_TARGET_PLATFORM ?= linux/$(TOOL_ARCH)
CONTAINER_IMAGE_SOURCE ?= https://github.com/sojournerdev/anya
CONTAINER_IMAGE_REVISION ?= $(GIT_COMMIT)
CONTAINER_IMAGE_VERSION ?= dev
CONTAINER_IMAGE_CREATED := $(shell date -u +%Y-%m-%dT%H:%M:%SZ)
CONTAINER_HTTP_PORT ?= 8080
HTTP_REQUEST_TIMEOUT_SECONDS ?= 2

# Development defaults

DEV_PORT ?= $(CONTAINER_HTTP_PORT)
DEV_SMOKE_PORT ?= 0
DEV_READY_TIMEOUT_SECONDS ?= 30
DEV_PROVIDER ?= replay

# Local Kubernetes integration defaults
KUBE_ROLLOUT_TIMEOUT ?= 120s
K8S_LOCAL_PORT ?= $(CONTAINER_HTTP_PORT)
K8S_REMOTE_PORT ?= $(CONTAINER_HTTP_PORT)
K8S_READY_TIMEOUT_SECONDS ?= 30
KIND_CLUSTER_NAME ?= anya
KIND_CONTEXT ?= kind-$(KIND_CLUSTER_NAME)

.PHONY: help

##@ Help

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*##"; printf "Usage:\n  make \033[36m<target>\033[0m\n"} /^##@/ {printf "\n\033[1m%s\033[0m\n", substr($$0, 5)} /^[a-zA-Z0-9_%-]+:.*##/ {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

.PHONY: install-tools clean-tools

##@ Tools

install-tools: $(GOVULNCHECK) $(GOLANGCI_LINT) $(KIN_OPENAPI) $(KIND_TOOL) $(HELM_TOOL) ## Install pinned local tools

$(GOVULNCHECK):
	@set -eu; \
	install_dir=$$(mktemp -d); \
	trap 'rm -rf "$$install_dir"' EXIT; \
	GOBIN="$$install_dir" go install golang.org/x/vuln/cmd/govulncheck@$(GOVULNCHECK_VERSION); \
	mkdir -p "$(TOOLS_DIR)"; \
	mv "$$install_dir/govulncheck" "$@"; \
	printf 'Installed govulncheck %s\n' "$(GOVULNCHECK_VERSION)"

$(GOLANGCI_LINT):
	@set -eu; \
	install_dir=$$(mktemp -d); \
	trap 'rm -rf "$$install_dir"' EXIT; \
	GOBIN="$$install_dir" go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@$(GOLANGCI_LINT_VERSION); \
	mkdir -p "$(TOOLS_DIR)"; \
	mv "$$install_dir/golangci-lint" "$@"; \
	printf 'Installed golangci-lint %s\n' "$(GOLANGCI_LINT_VERSION)"

$(KIN_OPENAPI):
	@set -eu; \
	install_dir=$$(mktemp -d); \
	trap 'rm -rf "$$install_dir"' EXIT; \
	GOBIN="$$install_dir" go install github.com/getkin/kin-openapi/cmd/validate@$(KIN_OPENAPI_VERSION); \
	mkdir -p "$(TOOLS_DIR)"; \
	mv "$$install_dir/validate" "$@"; \
	printf 'Installed kin-openapi %s\n' "$(KIN_OPENAPI_VERSION)"

$(KIND_TOOL):
	@set -eu; \
	install_dir=$$(mktemp -d); \
	trap 'rm -rf "$$install_dir"' EXIT; \
	GOBIN="$$install_dir" go install sigs.k8s.io/kind@$(KIND_VERSION); \
	mkdir -p "$(TOOLS_DIR)"; \
	mv "$$install_dir/kind" "$@"; \
	printf 'Installed kind %s\n' "$(KIND_VERSION)"

$(HELM_TOOL):
	@set -eu; \
	install_dir=$$(mktemp -d); \
	trap 'rm -rf "$$install_dir"' EXIT; \
	GOBIN="$$install_dir" go install helm.sh/helm/v3/cmd/helm@$(HELM_VERSION); \
	mkdir -p "$(TOOLS_DIR)"; \
	mv "$$install_dir/helm" "$@"; \
	printf 'Installed helm %s\n' "$(HELM_VERSION)"

clean-tools: ## Remove local tools
	rm -rf $(TOOLS_DIR)

.PHONY: build test race vet fmt fmt-check fix

##@ Go

build: ## Build all packages
	go build -mod=readonly ./...

test: ## Run unit tests
	go test -mod=readonly ./...

race: ## Run tests with the race detector
	go test -mod=readonly -race ./...

vet: ## Run go vet
	go vet -mod=readonly ./...

fmt: ## Format Go source
	go fmt ./...

fmt-check: ## Verify Go source formatting
	@test -z "$$(gofmt -l $$(git ls-files --cached --others --exclude-standard -- '*.go'))"

fix: ## Apply standard Go fixes
	go fix ./...

.PHONY: mod-tidy mod-tidy-check mod-verify vuln lint openapi-check openapi-docs

##@ Quality

mod-tidy: ## Synchronize go.mod and go.sum with the source tree
	go mod tidy

mod-tidy-check: ## Verify go.mod and go.sum need no changes
	go mod tidy -diff

mod-verify: ## Verify downloaded modules against go.sum
	go mod verify

vuln: install-tools ## Run govulncheck
	$(GOVULNCHECK) ./...

lint: install-tools ## Run golangci-lint
	$(GOLANGCI_LINT) run

openapi-check: $(KIN_OPENAPI) ## Validate the OpenAPI contract
	$(KIN_OPENAPI) \
		-defaults=true \
		-examples=true \
		-patterns=true \
		$(OPENAPI_SPEC)

openapi-docs: openapi-check ## Generate a standalone HTML API reference from the OpenAPI contract
	mkdir -p "$(OPENAPI_DOCS_DIR)"
	docker run --rm \
		--volume "$(CURDIR):/work:ro" \
		--volume "$(CURDIR)/$(OPENAPI_DOCS_DIR):/out" \
		redocly/cli:$(REDOCLY_VERSION) \
		build-docs "/work/$(OPENAPI_SPEC)" --output "/out/index.html"

.PHONY: dev-run dev-container-run dev-container-smoke

##@ Development

dev-run: ## Run Anya locally with the development provider
	@AGENT_PROVIDER="$(DEV_PROVIDER)" go run ./cmd/node-agent

dev-container-run: container-build ## Run the local development container
	@docker run --rm --publish "$(DEV_PORT):$(CONTAINER_HTTP_PORT)" \
		--env AGENT_PROVIDER="$(DEV_PROVIDER)" \
		"$(CONTAINER_IMAGE)"

dev-container-smoke: container-build ## Run the local container smoke test
	@CONTAINER_IMAGE="$(CONTAINER_IMAGE)" \
	AGENT_PROVIDER="$(DEV_PROVIDER)" \
	CONTAINER_HTTP_PORT="$(CONTAINER_HTTP_PORT)" \
	HTTP_REQUEST_TIMEOUT_SECONDS="$(HTTP_REQUEST_TIMEOUT_SECONDS)" \
	SMOKE_HOST_PORT="$(DEV_SMOKE_PORT)" \
	SMOKE_READY_TIMEOUT_SECONDS="$(DEV_READY_TIMEOUT_SECONDS)" \
		./hack/smoke-container.sh

.PHONY: container-build

##@ Container

container-build: ## Build the local Anya container image
	@IMAGE="$(CONTAINER_IMAGE)" \
	TARGET_PLATFORM="$(CONTAINER_TARGET_PLATFORM)" \
	IMAGE_REVISION="$(CONTAINER_IMAGE_REVISION)" \
	IMAGE_SOURCE="$(CONTAINER_IMAGE_SOURCE)" \
	IMAGE_VERSION="$(CONTAINER_IMAGE_VERSION)" \
	IMAGE_CREATED="$(CONTAINER_IMAGE_CREATED)" \
		./hack/build-container.sh

.PHONY: nvml-integration-test kind-down

##@ Local Kubernetes Integration

nvml-integration-test: $(KIND_TOOL) $(HELM_TOOL) ## Test Anya's NVML integration with Kind and Mokka
	@KIND_BIN="$(abspath $(KIND_TOOL))" \
	HELM_BIN="$(abspath $(HELM_TOOL))" \
	KIND_VERSION="$(KIND_VERSION)" \
	KIND_CLUSTER_NAME="$(KIND_CLUSTER_NAME)" \
	KIND_CONTEXT="$(KIND_CONTEXT)" \
	CONTAINER_IMAGE="$(CONTAINER_IMAGE)" \
	CONTAINER_TARGET_PLATFORM="$(CONTAINER_TARGET_PLATFORM)" \
	CONTAINER_IMAGE_SOURCE="$(CONTAINER_IMAGE_SOURCE)" \
	CONTAINER_IMAGE_REVISION="$(CONTAINER_IMAGE_REVISION)" \
	CONTAINER_IMAGE_VERSION="$(CONTAINER_IMAGE_VERSION)" \
	CONTAINER_IMAGE_CREATED="$(CONTAINER_IMAGE_CREATED)" \
	KUBE_ROLLOUT_TIMEOUT="$(KUBE_ROLLOUT_TIMEOUT)" \
	K8S_LOCAL_PORT="$(K8S_LOCAL_PORT)" \
	K8S_REMOTE_PORT="$(K8S_REMOTE_PORT)" \
	K8S_READY_TIMEOUT_SECONDS="$(K8S_READY_TIMEOUT_SECONDS)" \
	HTTP_REQUEST_TIMEOUT_SECONDS="$(HTTP_REQUEST_TIMEOUT_SECONDS)" \
		./hack/test-nvml-integration.sh

kind-down: $(KIND_TOOL) ## Delete the disposable Kind integration cluster
	@"$(KIND_TOOL)" delete cluster --name "$(KIND_CLUSTER_NAME)"

.PHONY: static-checks tests security-checks ci

##@ CI

static-checks: fmt-check mod-tidy-check mod-verify vet lint openapi-check ## Run formatting, dependency, vet, lint, and OpenAPI checks

tests: test race ## Run unit and race tests

security-checks: vuln ## Run dependency security checks

ci: static-checks tests build security-checks ## Run the complete CI quality gate
