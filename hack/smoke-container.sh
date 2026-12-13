#!/bin/sh
set -eu

host_address=127.0.0.1
container_id=''
host_port=''
base_url=''
endpoint_attempts=3

require_tool() {
	if command -v "$1" >/dev/null 2>&1; then
		return 0
	fi

	printf 'required command not found: %s\n' "$1" >&2
	return 127
}

remove_smoke_container() {
	if [ -n "$container_id" ]; then
		docker rm --force "$container_id" >/dev/null 2>&1 || :
	fi
}

report_smoke_failure() {
	printf '%s\n' 'container smoke test failed' >&2
	if [ -n "$container_id" ]; then
		docker inspect --format 'container status: {{.State.Status}}' "$container_id" >&2 || :
		docker logs "$container_id" >&2 || :
	fi
}

start_smoke_container() {
	if [ "$SMOKE_HOST_PORT" = "0" ]; then
		container_id=$(docker run --detach \
			--publish "${host_address}::${CONTAINER_HTTP_PORT}" \
			--env AGENT_PROVIDER="$AGENT_PROVIDER" \
			"$CONTAINER_IMAGE")
		host_port=$(docker port "$container_id" "${CONTAINER_HTTP_PORT}/tcp" |
			awk -F: 'NR == 1 {print $NF}')
	else
		container_id=$(docker run --detach \
			--publish "${host_address}:${SMOKE_HOST_PORT}:${CONTAINER_HTTP_PORT}" \
			--env AGENT_PROVIDER="$AGENT_PROVIDER" \
			"$CONTAINER_IMAGE")
		host_port=$SMOKE_HOST_PORT
	fi

	base_url="http://${host_address}:${host_port}"
}

wait_for_container_readiness() {
	attempt=1
	while [ "$attempt" -le "$SMOKE_READY_TIMEOUT_SECONDS" ]; do
		if curl --fail --silent --max-time "$HTTP_REQUEST_TIMEOUT_SECONDS" \
			"${base_url}/readyz" >/dev/null; then
			return 0
		fi
		sleep 1
		attempt=$((attempt + 1))
	done

	report_smoke_failure
	return 1
}

verify_container_endpoints() {
	attempt=1
	while [ "$attempt" -le "$endpoint_attempts" ]; do
		if curl --fail --silent --max-time "$HTTP_REQUEST_TIMEOUT_SECONDS" \
			"${base_url}/healthz" >/dev/null &&
			curl --fail --silent --max-time "$HTTP_REQUEST_TIMEOUT_SECONDS" \
				"${base_url}/v1/state" |
				jq -e '.availability == "available"' >/dev/null; then
			return 0
		fi
		sleep 1
		attempt=$((attempt + 1))
	done

	report_smoke_failure
	return 1
}

main() {
	require_tool docker
	require_tool curl
	require_tool jq
	trap remove_smoke_container EXIT HUP INT TERM

	start_smoke_container
	wait_for_container_readiness
	verify_container_endpoints
	printf '%s\n' 'container smoke test passed'
}

main "$@"
