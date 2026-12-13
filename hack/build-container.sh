#!/bin/sh
set -eu

build_container_image() {
	docker buildx build \
		--quiet \
		--platform "$TARGET_PLATFORM" \
		--file Containerfile \
		--build-arg "IMAGE_REVISION=$IMAGE_REVISION" \
		--build-arg "IMAGE_SOURCE=$IMAGE_SOURCE" \
		--build-arg "IMAGE_VERSION=$IMAGE_VERSION" \
		--build-arg "IMAGE_CREATED=$IMAGE_CREATED" \
		--tag "$IMAGE" \
		--load \
		. >/dev/null
}

main() {
	build_container_image
	printf 'image build passed: %s\n' "$IMAGE"
}

main "$@"
