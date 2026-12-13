#!/bin/sh
set -eu

host_address=127.0.0.1
endpoint_attempts=3

kind_kubernetes_version=v1.37.0
kind_node_image=kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5
mokka_release=nvml-mock
mokka_namespace=mokka
mokka_chart=oci://ghcr.io/nvidia/k8s-test-infra/chart/nvml-mock
mokka_chart_version=0.9.0
k8s_service=anya-agent
cluster_created=false
rendered_overlay_directory=''
port_forward_pid=''
port_forward_log=''
base_url=''

require_tool() {
	if command -v "$1" >/dev/null 2>&1; then
		return 0
	fi

	printf 'required command not found: %s\n' "$1" >&2
	return 127
}

check_prerequisites() {
	for tool in docker kubectl make curl jq; do
		require_tool "$tool"
	done
	require_tool "$KIND_BIN"
	require_tool "$HELM_BIN"

	installed_kind_version=$("$KIND_BIN" version)
	case "$installed_kind_version" in
		*"kind $KIND_VERSION "*) ;;
		*)
			printf 'Kind %s is required; found: %s\n' \
				"$KIND_VERSION" "$installed_kind_version" >&2
				return 2
			;;
	esac

	if ! "$HELM_BIN" upgrade --help | grep -Fq -- '--hide-notes'; then
		printf '%s\n' 'Helm 3.16+ with --hide-notes is required' >&2
		return 2
	fi

	docker info >/dev/null
}

cleanup_integration_test() {
	status=$?
	trap - EXIT
	if [ -n "$port_forward_pid" ]; then
		kill "$port_forward_pid" 2>/dev/null || :
		wait "$port_forward_pid" 2>/dev/null || :
	fi
	if [ -n "$port_forward_log" ]; then
		rm -f "$port_forward_log" || :
	fi
	if [ -n "$rendered_overlay_directory" ]; then
		rm -rf "$rendered_overlay_directory" || :
	fi
	if [ "$cluster_created" = true ]; then
		printf 'Kind cluster %s left running; remove it with make kind-down\n' \
			"$KIND_CLUSTER_NAME"
	fi
	exit "$status"
}

ensure_kind_cluster() {
	clusters=$("$KIND_BIN" get clusters)
	if printf '%s\n' "$clusters" | grep -Fxq "$KIND_CLUSTER_NAME"; then
		:
	else
		"$KIND_BIN" create cluster --name "$KIND_CLUSTER_NAME" \
			--image "$kind_node_image" --wait 120s
		cluster_created=true
	fi

	node_versions=$(kubectl --context "$KIND_CONTEXT" get nodes \
		-o 'jsonpath={range .items[*]}{.status.nodeInfo.kubeletVersion}{"\n"}{end}')
	unique_node_versions=$(printf '%s\n' "$node_versions" | sort -u)
	if [ "$unique_node_versions" != "$kind_kubernetes_version" ]; then
		printf 'Kind cluster must use Kubernetes %s; found: %s\n' \
			"$kind_kubernetes_version" "$unique_node_versions" >&2
		return 2
	fi
}

install_mokka_chart() {
	"$HELM_BIN" upgrade --install "$mokka_release" "$mokka_chart" \
		--version "$mokka_chart_version" \
		--kube-context "$KIND_CONTEXT" \
		--namespace "$mokka_namespace" \
		--create-namespace --hide-notes
	kubectl --context "$KIND_CONTEXT" --namespace "$mokka_namespace" \
		rollout status daemonset/nvml-mock --timeout=5m
}

build_and_load_container_image() {
	make --no-print-directory container-build \
		CONTAINER_IMAGE="$CONTAINER_IMAGE" \
		CONTAINER_TARGET_PLATFORM="$CONTAINER_TARGET_PLATFORM" \
		CONTAINER_IMAGE_SOURCE="$CONTAINER_IMAGE_SOURCE" \
		CONTAINER_IMAGE_REVISION="$CONTAINER_IMAGE_REVISION" \
		CONTAINER_IMAGE_VERSION="$CONTAINER_IMAGE_VERSION" \
		CONTAINER_IMAGE_CREATED="$CONTAINER_IMAGE_CREATED"
	"$KIND_BIN" load docker-image "$CONTAINER_IMAGE" --name "$KIND_CLUSTER_NAME"
}

render_kustomize_overlay() {
	image_name=${CONTAINER_IMAGE%:*}
	image_tag=${CONTAINER_IMAGE##*:}
	rendered_overlay_directory=$(mktemp -d \
		"deploy/k8s/overlays/.anya-render.XXXXXX")
	cat >"$rendered_overlay_directory/kustomization.yaml" <<EOF
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../kind
commonAnnotations:
  org.opencontainers.image.revision: $CONTAINER_IMAGE_REVISION
images:
  - name: anya
    newName: $image_name
    newTag: $image_tag
EOF
}

apply_kustomize_overlay() {
	render_kustomize_overlay
	kubectl --context "$KIND_CONTEXT" apply \
		--server-side \
		-f deploy/k8s/base/namespace.yaml
	k8s_namespace=$(kubectl --context "$KIND_CONTEXT" \
		get namespaces --selector=app.kubernetes.io/part-of=anya --output json |
		jq -er '.items | if length == 1 then .[0].metadata.name else error("expected exactly one Anya namespace") end')
	kubectl --context "$KIND_CONTEXT" --namespace "$k8s_namespace" \
		delete daemonset/anya --ignore-not-found --wait=true
	kubectl --context "$KIND_CONTEXT" apply \
		--server-side \
		-k "$rendered_overlay_directory"
}

wait_for_anya_rollout() {
	kubectl --context "$KIND_CONTEXT" --namespace "$k8s_namespace" \
		rollout status daemonset/anya --timeout="$KUBE_ROLLOUT_TIMEOUT"
}

start_service_port_forward() {
	port_forward_log=$(mktemp)
	kubectl --context "$KIND_CONTEXT" \
		--namespace "$k8s_namespace" \
		port-forward \
		"service/$k8s_service" \
		"$K8S_LOCAL_PORT:$K8S_REMOTE_PORT" >"$port_forward_log" 2>&1 &
	port_forward_pid=$!
	base_url="http://${host_address}:${K8S_LOCAL_PORT}"
}

wait_for_service_readiness() {
	attempt=1
	while [ "$attempt" -le "$K8S_READY_TIMEOUT_SECONDS" ]; do
		if ! kill -0 "$port_forward_pid" 2>/dev/null; then
			printf '%s\n' 'port-forward exited unexpectedly' >&2
			cat "$port_forward_log" >&2 || :
			return 1
		fi
		if curl --fail --silent --show-error --max-time "$HTTP_REQUEST_TIMEOUT_SECONDS" \
			"${base_url}/readyz" >/dev/null 2>&1; then
			return 0
		fi
		sleep 1
		attempt=$((attempt + 1))
	done
	printf '%s\n' 'agent did not become ready' >&2
	cat "$port_forward_log" >&2 || :
	return 1
}

verify_agent_api_once() {
	curl --fail --silent --show-error --max-time "$HTTP_REQUEST_TIMEOUT_SECONDS" \
		"${base_url}/healthz" >/dev/null
	published_state_json=$(curl --fail --silent --show-error --max-time "$HTTP_REQUEST_TIMEOUT_SECONDS" \
		"${base_url}/v1/state")
	printf '%s\n' "$published_state_json" | jq -er '
		if .availability == "available" and
			.health == "healthy" and
			(.snapshot.sequence | type == "number" and . > 0) and
			(.snapshot.identity.id | type == "string" and length > 0) and
			(.snapshot.identity.model | type == "string" and length > 0)
		then
			"      state: available, \(.health); GPU: \(.snapshot.identity.model); sequence: \(.snapshot.sequence)"
		else
			error("state response did not contain a healthy GPU snapshot")
		end
	'
}

verify_anya_service() {
	printf '%s\n' '[1/2] forward service and wait for readiness'
	start_service_port_forward
	wait_for_service_readiness
	printf '%s\n' '      passed'

	printf '%s\n' '[2/2] validate published service state'
	attempt=1
	while [ "$attempt" -le "$endpoint_attempts" ]; do
		if verify_agent_api_once; then
			printf '%s\n' '      passed'
			return 0
		fi
		sleep 1
		attempt=$((attempt + 1))
	done
	printf '%s\n' 'service API validation failed' >&2
	return 1
}

main() {
	check_prerequisites
	trap cleanup_integration_test EXIT
	trap 'exit 129' HUP
	trap 'exit 130' INT
	trap 'exit 143' TERM

	printf '%s\n' '[1/5] Ensuring Kind cluster'
	ensure_kind_cluster

	printf '%s\n' '[2/5] Installing Mokka'
	install_mokka_chart

	printf '%s\n' '[3/5] Building and loading Anya image'
	build_and_load_container_image

	printf '%s\n' '[4/5] Deploying Anya'
	apply_kustomize_overlay

	wait_for_anya_rollout
	printf '%s\n' '[5/5] Verifying Anya API'
	
	verify_anya_service
	printf '%s\n' 'Kind + Mokka NVML integration test passed'
}

main "$@"
