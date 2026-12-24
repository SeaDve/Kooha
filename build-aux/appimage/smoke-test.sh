#!/usr/bin/env bash
# Smoke-test an AppDir or extracted AppImage.
#
# Set SMOKE_TEST_CORE_ONLY=1 when test tools (gst-inspect-1.0, gst-launch-1.0,
# image-check) were stripped from the final AppDir before packaging.

set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <AppDir>" >&2
    exit 2
fi

APPDIR="$(cd "$1" && pwd)"
export APPDIR
CORE_ONLY="${SMOKE_TEST_CORE_ONLY:-0}"

for file in AppRun appimage-env.sh .DirIcon; do
    if [ ! -e "$APPDIR/$file" ]; then
        echo "Missing required AppDir file: $file" >&2
        exit 1
    fi
done

if command -v desktop-file-validate >/dev/null 2>&1; then
    for desktop in "$APPDIR"/*.desktop; do
        desktop-file-validate "$desktop"
    done
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

export HOME="$WORK/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_CACHE_HOME="$HOME/.cache"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"

# Let GLib find schemas through XDG_DATA_DIRS; GSETTINGS_SCHEMA_DIR is a
# single-directory variable and must not contain colon-joined paths.
unset GSETTINGS_SCHEMA_DIR
export GST_REGISTRY="$XDG_CACHE_HOME/registry.bin"
# shellcheck source=appimage-env.sh
. "$APPDIR/appimage-env.sh"

setup_glycin_config "$WORK/glycin-data"
GLYCIN_DATA_DIR="$WORK/glycin-data"
export GLYCIN_DATA_DIR

echo "==> Checking binary startup, resources, and gettext initialization..."
"$APPDIR/AppRun" --help > "$WORK/help.txt"
test -s "$WORK/help.txt"

for gl_lib in libEGL.so.1 libGL.so.1 libGLESv2.so.2 libGLX.so.0; do
    if [ ! -e "$APPDIR/shared/lib/$gl_lib" ]; then
        echo "Missing bundled OpenGL/GLES library: $gl_lib" >&2
        exit 1
    fi
done

if [ "$CORE_ONLY" != "1" ]; then
    GST_INSPECT="$APPDIR/bin/gst-inspect-1.0"
    GST_LAUNCH="$APPDIR/bin/gst-launch-1.0"

    echo "==> Checking bundled GStreamer elements..."
    "$GST_INSPECT" --version
    elements=(
        pipewiresrc
        pulsesrc
        videoconvert
        videoscale
        videoflip
        videorate
        videocrop
        compositor
        queue
        capsfilter
        audioconvert
        audioresample
        audiomixer
        audiorate
        vp8enc
        vp9enc
        av1enc
        x264enc
        opusenc
        lamemp3enc
        webmmux
        mp4mux
        matroskamux
        h264parse
        mpegaudioparse
        glsinkbin
        filesink
        fakesrc
        fakesink
    )
    for element in "${elements[@]}"; do
        if ! "$GST_INSPECT" "$element" > /dev/null; then
            echo "Missing GStreamer element in bundle: $element" >&2
            exit 1
        fi
    done

    "$GST_INSPECT" pulseaudio > "$WORK/pulse-plugin.txt"
    grep -q "pulsedeviceprovider" "$WORK/pulse-plugin.txt"

    echo "==> Encoding sample video/audio with bundled codecs and muxers..."
    "$GST_LAUNCH" -e -q videotestsrc num-buffers=10 ! videoconvert ! vp8enc deadline=1 ! webmmux ! filesink location="$WORK/test.webm"
    "$GST_LAUNCH" -e -q videotestsrc num-buffers=10 ! videoconvert ! x264enc speed-preset=ultrafast ! h264parse ! mp4mux ! filesink location="$WORK/test.mp4"
    "$GST_LAUNCH" -e -q videotestsrc num-buffers=10 ! videoconvert ! x264enc speed-preset=ultrafast ! h264parse ! matroskamux ! filesink location="$WORK/test.mkv"
    "$GST_LAUNCH" -e -q audiotestsrc num-buffers=20 ! audioconvert ! opusenc ! filesink location="$WORK/test.opus"
    "$GST_LAUNCH" -e -q audiotestsrc num-buffers=20 ! audioconvert ! lamemp3enc ! mpegaudioparse ! filesink location="$WORK/test.mp3"

    for output in test.webm test.mp4 test.mkv test.opus test.mp3; do
        if [ ! -s "$WORK/$output" ]; then
            echo "Encoded output is missing or empty: $output" >&2
            exit 1
        fi
    done
fi

echo "==> Checking full GUI startup under Xvfb and a private D-Bus session..."
set +e
dbus-run-session -- xvfb-run -a -s "-screen 0 1280x1024x24" \
    timeout --kill-after=3s 8s \
    env RUST_LOG=kooha=debug GDK_BACKEND=x11 \
    "$APPDIR/AppRun" > "$WORK/gui.log" 2>&1
status=$?
set -e

cat "$WORK/gui.log"

if [ "$status" -ne 124 ]; then
    echo "Kooha exited before timeout (status $status); expected it to stay running." >&2
    exit 1
fi

grep -q "Kooha (io.github.seadve.Kooha)" "$WORK/gui.log"
grep -q "Datadir: $APPDIR/share/kooha" "$WORK/gui.log"
if grep -E "panicked at|Could not load gresource|Settings schema .* is not installed" "$WORK/gui.log"; then
    echo "Found fatal runtime errors in Kooha startup log." >&2
    exit 1
fi

if [ "$CORE_ONLY" != "1" ]; then
    echo "==> Checking SVG loading via GdkTexture and GdkPixbuf..."
    dbus-run-session -- xvfb-run -a -s "-screen 0 1280x1024x24" \
        "$APPDIR/bin/image-check" \
        "$APPDIR/share/icons/hicolor/scalable/apps/io.github.seadve.Kooha.svg"
fi

echo "All AppImage smoke tests passed."
