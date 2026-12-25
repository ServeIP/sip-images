#!/usr/bin/env bash
#
# Build and push SIP Games images with docker buildx.
#
#   ./build.sh java/21 games/rust steamcmd/sniper
#   ./build.sh --all
#   PUSH=0 ./build.sh java/21          # build only, load nothing, push nothing
#   PLATFORMS=linux/amd64 ./build.sh java/21
#   FRESH=1 ./build.sh --all            # ignore the build cache
#
# Every argument is an image directory, <family>/<tag>, holding a Dockerfile.
# It is pushed as ghcr.io/serveip/sip-images/<family>:<tag>, for example
# java/21 -> ghcr.io/serveip/sip-images/java:21.
#
# The build context is the family directory when it holds a shared
# entrypoint.sh (java, steamcmd), otherwise the image directory itself, the same
# as upstream's workflows.
#
# Log in first: echo "$GHCR_TOKEN" | docker login ghcr.io -u <user> --password-stdin
# Multi-platform builds need a buildx builder with QEMU (docker run --privileged
# --rm tonistiigi/binfmt --install arm64) and the docker-container driver
# (docker buildx create --use).

set -euo pipefail

REGISTRY="${REGISTRY:-ghcr.io/serveip/sip-images}"
PUSH="${PUSH:-1}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
	sed -n '3,20p' "$0" | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

# Platforms per image, as upstream built them. Only images whose base image
# and packages exist for arm64 are built for it.
platforms_for() {
	if [[ -n "${PLATFORMS:-}" ]]; then
		echo "$PLATFORMS"
		return
	fi
	case "$1" in
		java/* | installers/alpine | installers/java_*) echo "linux/amd64,linux/arm64" ;;
		*) echo "linux/amd64" ;;
	esac
}

all_images() {
	(cd "$ROOT" && find . -mindepth 3 -maxdepth 3 -name Dockerfile -printf '%h\n' | sed 's|^\./||' | sort)
}

build_one() {
	local dir="${1%/}"
	local family="${dir%%/*}"
	local tag="${dir#*/}"
	tag="${tag//\//_}"

	if [[ "$dir" != */* || ! -f "$ROOT/$dir/Dockerfile" ]]; then
		echo "error: $dir is not an image directory (<family>/<tag>/Dockerfile)" >&2
		return 1
	fi

	local context="$ROOT/$dir"
	if [[ -f "$ROOT/$family/entrypoint.sh" ]]; then
		context="$ROOT/$family"
	fi

	# A Windows checkout made before .gitattributes, or a copy of one, has CRLF line endings.
	# bash inside the container then fails on "$'\r': command not found" (seen 2026-12-25).
	local crlf
	crlf="$(grep -rlIP '\r' "$context" || true)"
	if [[ -n "$crlf" ]]; then
		echo "error: CRLF line endings in the build context of $dir; check the files out again (git rm --cached -r . && git reset --hard):" >&2
		echo "$crlf" >&2
		return 1
	fi

	local image="$REGISTRY/$family:$tag"
	local platforms
	platforms="$(platforms_for "$dir")"
	local revision
	revision="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"

	# Always pull the base image again, so a release never builds on a stale or damaged local copy.
	local output=(--pull)
	if [[ "$PUSH" == "1" ]]; then
		output+=(--push)
	fi
	if [[ "${FRESH:-0}" == "1" ]]; then
		output+=(--no-cache)
	fi

	echo "==> $image ($platforms)"
	docker buildx build \
		--file "$ROOT/$dir/Dockerfile" \
		--platform "$platforms" \
		--label "org.opencontainers.image.source=https://github.com/ServeIP/sip-images" \
		--label "org.opencontainers.image.revision=$revision" \
		--label "org.opencontainers.image.created=$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
		--tag "$image" \
		"${output[@]}" \
		"$context"
}

main() {
	if [[ $# -eq 0 ]]; then
		usage 1
	fi

	local images=()
	case "$1" in
		-h | --help) usage 0 ;;
		--all) mapfile -t images < <(all_images) ;;
		--list)
			all_images
			exit 0
			;;
		*) images=("$@") ;;
	esac

	local failed=()
	for dir in "${images[@]}"; do
		if ! build_one "$dir"; then
			failed+=("$dir")
		fi
	done

	if [[ ${#failed[@]} -gt 0 ]]; then
		echo "failed: ${failed[*]}" >&2
		exit 1
	fi
}

main "$@"
