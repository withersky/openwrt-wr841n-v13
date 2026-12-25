#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
OUT_DIR="$BUILD_DIR/out"
IMAGE="${IMAGE:-openwrt-wr841n-builder:local}"
OPENWRT_VERSION="${OPENWRT_VERSION:-v25.12.7}"
VARIANTS="${VARIANTS:-usb no-usb}"

if ! command -v docker >/dev/null 2>&1; then
	echo "ERROR: docker is not installed or not in PATH" >&2
	exit 1
fi

mkdir -p "$OUT_DIR"

docker build -t "$IMAGE" -f "$BUILD_DIR/Dockerfile" "$BUILD_DIR"

RUN_ARGS=(
	--rm
	-e "LOCAL_UID=$(id -u)"
	-e "LOCAL_GID=$(id -g)"
	-e "OPENWRT_VERSION=$OPENWRT_VERSION"
	-e "VARIANTS=$VARIANTS"
	-e "JOBS=${JOBS:-}"
	-e "BUILD_DATETIME=${BUILD_DATETIME:-}"
	-v "$ROOT_DIR:/src:ro"
	-v "$OUT_DIR:/out"
)

if [ -t 0 ] && [ -t 1 ]; then
	RUN_ARGS+=(-it)
fi

exec docker run "${RUN_ARGS[@]}" "$IMAGE"
