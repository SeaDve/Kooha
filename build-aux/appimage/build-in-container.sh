#!/usr/bin/env bash
# Build the Kooha AppImage from any Linux host using Docker or Podman.

set -euo pipefail

SOURCE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ENGINE="${CONTAINER_ENGINE:-docker}"
IMAGE="${APPIMAGE_BUILDER_IMAGE:-kooha-appimage-builder:local}"
CACHE_VOLUME="${APPIMAGE_CACHE_VOLUME:-kooha-appimage-build-cache}"
OUTDIR="${OUTDIR:-$SOURCE_ROOT/build/appimage-release}"

echo "Building AppImage builder image ($IMAGE)..."
"$ENGINE" build \
    --tag "$IMAGE" \
    --file "$SOURCE_ROOT/build-aux/appimage/Dockerfile" \
    "$SOURCE_ROOT/build-aux/appimage"

mkdir -p "$OUTDIR"

echo "Building Kooha AppImage inside Ubuntu 26.04 container..."
"$ENGINE" run --rm -i \
    -e HOST_UID="$(id -u)" \
    -e HOST_GID="$(id -g)" \
    -e GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-SeaDve/Kooha}" \
    -e UPDATE_INFO="${UPDATE_INFO-}" \
    -v "$SOURCE_ROOT:/src:ro" \
    -v "$OUTDIR:/out" \
    -v "$CACHE_VOLUME:/cache" \
    "$IMAGE" \
    bash -s <<'CONTAINER_EOF'
set -euo pipefail

mkdir -p /work/src /tmp/dist
tar -C /src \
    --exclude=./.git \
    --exclude=./build \
    --exclude=./target \
    --exclude=./_build \
    -cf - . | tar -C /work/src -xf -

cd /work/src
BUILD_DIR=/cache/build OUTDIR=/tmp/dist ./build-aux/appimage/build-appimage.sh

shopt -s nullglob
rm -f /out/Kooha-*-*.AppImage /out/Kooha-*-*.AppImage.zsync /out/Kooha-*-*.AppImage.sha256sum
cp -a /tmp/dist/. /out/
chown -R "${HOST_UID}:${HOST_GID}" /out
chmod -R a+rX /out
CONTAINER_EOF

if [ "${SKIP_PORTABILITY_TEST:-0}" != "1" ]; then
    DIST_DIR="$OUTDIR" "$SOURCE_ROOT/build-aux/appimage/test-portability.sh"
fi
