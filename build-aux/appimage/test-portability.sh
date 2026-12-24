#!/usr/bin/env bash
# Verify that the built AppImage runs on a minimal Ubuntu 24.04 system (glibc 2.39)
# with no GTK4, Libadwaita, or GStreamer host packages installed.

set -euo pipefail

SOURCE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ENGINE="${CONTAINER_ENGINE:-docker}"
DIST_DIR="${DIST_DIR:-$SOURCE_ROOT/build/appimage/dist}"

APPIMAGE_FILE="${1:-}"
if [ -z "$APPIMAGE_FILE" ]; then
    mapfile -t candidates < <(find "$DIST_DIR" -maxdepth 1 -name 'Kooha-*-x86_64.AppImage' -type f | sort)
    if [ "${#candidates[@]}" -ne 1 ]; then
        echo "Expected exactly one AppImage in $DIST_DIR, found ${#candidates[@]}." >&2
        echo "Pass the AppImage path explicitly as the first argument." >&2
        exit 1
    fi
    APPIMAGE_FILE="${candidates[0]}"
fi

APPIMAGE_DIR="$(cd "$(dirname "$APPIMAGE_FILE")" && pwd)"
APPIMAGE_NAME="$(basename "$APPIMAGE_FILE")"

if [ -f "$APPIMAGE_DIR/$APPIMAGE_NAME.sha256sum" ]; then
    (cd "$APPIMAGE_DIR" && sha256sum --check "$APPIMAGE_NAME.sha256sum")
fi

echo "Testing $APPIMAGE_NAME in a minimal Ubuntu 24.04 container..."
"$ENGINE" run --rm -i \
    -v "$APPIMAGE_DIR/$APPIMAGE_NAME:/input/$APPIMAGE_NAME:ro" \
    -v "$SOURCE_ROOT/build-aux/appimage/smoke-test.sh:/test-scripts/smoke-test.sh:ro" \
    ubuntu:24.04 \
    bash -s -- "/input/$APPIMAGE_NAME" <<'CONTAINER_EOF'
set -euo pipefail

APPIMAGE_IN="$1"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
    ca-certificates \
    dbus \
    fontconfig \
    fonts-dejavu-core \
    xvfb \
    xfonts-base \
    xauth

if ldconfig -p | grep libgtk-4; then
    echo "Test container unexpectedly has a system GTK4 library." >&2
    exit 1
fi

mkdir -p /work
cp "$APPIMAGE_IN" /work/Kooha.AppImage
chmod +x /work/Kooha.AppImage
cd /work

# Verify FUSE-less extraction and self-contained AppDir relocation.
./Kooha.AppImage --appimage-extract > /dev/null
env -u APPDIR -u SHARUN_DIR /work/squashfs-root/AppRun --help > /work/help.txt

# Verify direct AppImage launch with --appimage-extract-and-run.
./Kooha.AppImage --appimage-extract-and-run --help > /work/help-appimage.txt

# Run the core smoke test against the extracted final AppDir.
SMOKE_TEST_CORE_ONLY=1 bash /test-scripts/smoke-test.sh /work/squashfs-root

# Launch the AppImage file itself (extract-and-run mode) and verify GUI startup
# and runtime data relocation from its mounted AppDir.
set +e
dbus-run-session -- xvfb-run -a -s "-screen 0 1280x1024x24" \
    timeout --kill-after=3s 8s \
    env RUST_LOG=kooha=debug GDK_BACKEND=x11 \
    /work/Kooha.AppImage --appimage-extract-and-run > /work/gui-appimage.log 2>&1
status=$?
set -e

cat /work/gui-appimage.log
if [ "$status" -ne 124 ]; then
    echo "AppImage exited before timeout (status $status) in Ubuntu 24.04." >&2
    exit 1
fi
grep -F "Kooha (io.github.seadve.Kooha)" /work/gui-appimage.log
grep -E "Datadir: [^[:space:]]+/share/kooha" /work/gui-appimage.log
if grep -F "Datadir: /usr/share/kooha" /work/gui-appimage.log; then
    echo "AppImage used host /usr/share instead of bundled data directory." >&2
    exit 1
fi

echo "Portability test passed on minimal Ubuntu 24.04 (glibc $(ldd --version | sed -n '1s/.* //p'))."
CONTAINER_EOF
