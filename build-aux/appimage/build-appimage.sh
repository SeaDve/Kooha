#!/usr/bin/env bash
# Build Kooha and package it as an AppImage inside an Ubuntu 26.04 environment.
# Use build-in-container.sh to run this script from any host with Docker/Podman.

set -euo pipefail

APP_ID="io.github.seadve.Kooha"
SOURCE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$SOURCE_ROOT/build/appimage}"
MESON_BUILD_DIR="$BUILD_DIR/meson"
STAGE_DIR="$BUILD_DIR/stage"
APPDIR="${APPDIR:-$BUILD_DIR/AppDir}"
TOOLS_DIR="${TOOLS_DIR:-$BUILD_DIR/tools}"
OUTDIR="${OUTDIR:-$BUILD_DIR/dist}"

ARCH="${ARCH:-x86_64}"
if [ "$ARCH" != "x86_64" ] || [ "$(uname -m)" != "x86_64" ]; then
    echo "AppImage build currently supports x86_64 only (got ARCH=$ARCH, host $(uname -m))." >&2
    exit 1
fi

# Pinned packaging tools and their SHA-256 checksums.
SHARUN_VERSION="v0.8.1"
SHARUN_URL="https://github.com/VHSgunzo/sharun/releases/download/${SHARUN_VERSION}/sharun-x86_64"
SHARUN_SHA256="18d970f56eca2c527ffd3993b161b6bc340055129db14b394a77cb67d8bbfff9"

APPIMAGETOOL_VERSION="1.9.1"
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/${APPIMAGETOOL_VERSION}/appimagetool-x86_64.AppImage"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"

RUNTIME_VERSION="20251108"
RUNTIME_URL="https://github.com/AppImage/type2-runtime/releases/download/${RUNTIME_VERSION}/runtime-x86_64"
RUNTIME_SHA256="2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d"

fetch_verified() {
    local url="$1"
    local sha256="$2"
    local dest="$3"

    if [ -f "$dest" ] && echo "$sha256  $dest" | sha256sum --check --status; then
        chmod +x "$dest"
        return
    fi

    echo "Downloading $(basename "$dest") from $url"
    rm -f "$dest.tmp"
    curl --fail --location --retry 5 --retry-all-errors --output "$dest.tmp" "$url"
    if ! echo "$sha256  $dest.tmp" | sha256sum --check; then
        echo "Checksum mismatch for downloaded file: $url" >&2
        rm -f "$dest.tmp"
        exit 1
    fi
    mv -f "$dest.tmp" "$dest"
    chmod +x "$dest"
}

mkdir -p "$TOOLS_DIR" "$OUTDIR"

SHARUN_PATH="${SHARUN:-$TOOLS_DIR/sharun}"
APPIMAGETOOL_PATH="${APPIMAGETOOL:-$TOOLS_DIR/appimagetool}"
RUNTIME_PATH="${RUNTIME_FILE:-$TOOLS_DIR/runtime-x86_64}"

if [ -z "${SHARUN:-}" ]; then
    fetch_verified "$SHARUN_URL" "$SHARUN_SHA256" "$SHARUN_PATH"
fi
if [ -z "${APPIMAGETOOL:-}" ]; then
    fetch_verified "$APPIMAGETOOL_URL" "$APPIMAGETOOL_SHA256" "$APPIMAGETOOL_PATH"
fi
if [ -z "${RUNTIME_FILE:-}" ]; then
    fetch_verified "$RUNTIME_URL" "$RUNTIME_SHA256" "$RUNTIME_PATH"
fi

for tool in "$SHARUN_PATH" "$APPIMAGETOOL_PATH"; do
    if [ ! -x "$tool" ]; then
        echo "Packaging tool is missing or not executable: $tool" >&2
        exit 1
    fi
done
if [ ! -f "$RUNTIME_PATH" ]; then
    echo "AppImage runtime file is missing: $RUNTIME_PATH" >&2
    exit 1
fi

VERSION="$(sed -n "s/^  version: '\([^']*\)'.*/\1/p" "$SOURCE_ROOT/meson.build")"
if [ -z "$VERSION" ]; then
    echo "Could not determine project version from meson.build." >&2
    exit 1
fi
echo "Building Kooha $VERSION ($ARCH) AppImage..."

# Build and install into a staging directory using a /usr prefix. The binary
# relocates share/ paths at runtime when APPDIR or SHARUN_DIR is set.
if [ -d "$MESON_BUILD_DIR/meson-private" ]; then
    meson setup --reconfigure "$MESON_BUILD_DIR" "$SOURCE_ROOT" \
        --prefix=/usr --buildtype=release -Dprofile=default
else
    meson setup "$MESON_BUILD_DIR" "$SOURCE_ROOT" \
        --prefix=/usr --buildtype=release -Dprofile=default
fi
meson compile -C "$MESON_BUILD_DIR"

rm -rf "$STAGE_DIR"
DESTDIR="$STAGE_DIR" meson install --no-rebuild -C "$MESON_BUILD_DIR"

desktop-file-validate "$STAGE_DIR/usr/share/applications/$APP_ID.desktop"
appstreamcli validate --no-net "$STAGE_DIR/usr/share/metainfo/$APP_ID.metainfo.xml"

# Find runtime plugin directories and helper binaries.
LIB_DIR="$(pkg-config --variable=libdir gtk4)"
GST_PLUGIN_DIR="$(pkg-config --variable=pluginsdir gstreamer-1.0 || true)"
if [ -z "$GST_PLUGIN_DIR" ] || [ ! -d "$GST_PLUGIN_DIR" ]; then
    GST_PLUGIN_DIR="$LIB_DIR/gstreamer-1.0"
fi

mapfile -t scanners < <(find "$LIB_DIR" /usr/lib -type f -name gst-plugin-scanner -executable 2>/dev/null)
if [ "${#scanners[@]}" -eq 0 ]; then
    echo "Could not find gst-plugin-scanner." >&2
    exit 1
fi
GST_SCANNER="${scanners[0]}"

# Build a small helper used by smoke tests to verify SVG/image loading.
read -r -a pkg_flags <<< "$(pkg-config --cflags --libs gtk4 gdk-pixbuf-2.0)"
cc -O2 \
    "$SOURCE_ROOT/build-aux/appimage/image-check.c" \
    -o "$BUILD_DIR/image-check" \
    "${pkg_flags[@]}"

# Collect all binaries and dynamically loaded modules to bundle. Passing plugin
# .so files to lib4bin makes it bundle each module plus its library dependencies.
inputs=(
    "$STAGE_DIR/usr/bin/kooha"
    "$GST_SCANNER"
    "$(command -v gst-inspect-1.0)"
    "$(command -v gst-launch-1.0)"
    "$BUILD_DIR/image-check"
)

add_matches() {
    local dir="$1"
    shift
    local -a matches=()
    if [ -d "$dir" ]; then
        mapfile -t matches < <(find "$dir" "$@" ! -type d | sort)
        if [ "${#matches[@]}" -gt 0 ]; then
            inputs+=("${matches[@]}")
        fi
    fi
}

# Resolve GStreamer plugin modules for the exact element factories Kooha uses,
# deduplicated by plugin .so path. Resolving via gst-inspect avoids bundling
# unrelated plugins (and their heavy optional library dependencies).
required_factories=(
    pipewiresrc pulsesrc
    videotestsrc audiotestsrc
    videoconvert videoscale videoflip videorate videocrop compositor
    queue capsfilter filesink fakesrc fakesink typefind
    audioconvert audioresample audiomixer audiorate
    vp8enc vp9enc av1enc x264enc opusenc lamemp3enc
    webmmux mp4mux matroskamux h264parse mpegaudioparse
    glsinkbin glupload
)

declare -A plugin_files=()
for factory in "${required_factories[@]}"; do
    if ! factory_info="$(GST_PLUGIN_SYSTEM_PATH_1_0="$GST_PLUGIN_DIR" \
        GST_PLUGIN_PATH_1_0="$GST_PLUGIN_DIR" \
        GST_REGISTRY="$BUILD_DIR/gst-build-registry.bin" \
        gst-inspect-1.0 "$factory" 2>/dev/null)"; then
        echo "Required GStreamer factory missing in build environment: $factory" >&2
        exit 1
    fi
    plugin_path="$(printf '%s\n' "$factory_info" | sed -n 's/^  Filename[[:space:]]*\([^[:space:]]*\).*/\1/p')"
    if [ -z "$plugin_path" ] || [ ! -f "$plugin_path" ]; then
        echo "Could not determine plugin file for GStreamer factory '$factory'." >&2
        exit 1
    fi
    plugin_files["$plugin_path"]=1
done

# VA-API encoders register factories dynamically depending on the GPU/driver,
# so bundle their plugin module without requiring factories in headless CI.
for extra_plugin in "$GST_PLUGIN_DIR/libgstva.so" "$GST_PLUGIN_DIR/libgsttypefindfunctions.so"; do
    if [ -f "$extra_plugin" ]; then
        plugin_files["$extra_plugin"]=1
    fi
done

mapfile -t gst_plugin_inputs < <(printf '%s\n' "${!plugin_files[@]}" | sort)
inputs+=("${gst_plugin_inputs[@]}")

add_matches "$LIB_DIR/gdk-pixbuf-2.0" -name '*.so'
add_matches "$LIB_DIR/gio/modules" -name '*.so'
add_matches "$LIB_DIR/gtk-4.0" -name '*.so'
add_matches "$LIB_DIR/spa-0.2" -mindepth 2 -name '*.so'
# Pass only real DRI driver files to avoid lib4bin repeatedly stripping shared
# targets for each symlink; DRI symlinks are recreated directly below.
add_matches "$LIB_DIR/dri" -maxdepth 1 -type f -name '*.so'
add_matches "/usr/libexec/glycin-loaders" -type f -executable

# Bundle GLVND dispatch libraries (libepoxy/GStreamer GL dlopen these at runtime)
# and Mesa's EGL/GLX vendor libraries so the whole OpenGL/EGL stack is coherent.
for gl_vendor_lib in \
    "$LIB_DIR/libEGL.so.1" \
    "$LIB_DIR/libGL.so.1" \
    "$LIB_DIR/libGLESv2.so.2" \
    "$LIB_DIR/libGLX.so.0" \
    "$LIB_DIR/libOpenGL.so.0" \
    "$LIB_DIR/libEGL_mesa.so.0" \
    "$LIB_DIR/libGLX_mesa.so.0"; do
    if [ -e "$gl_vendor_lib" ]; then
        inputs+=("$gl_vendor_lib")
    fi
done

rm -rf "$APPDIR"
mkdir -p "$APPDIR"

echo "Bundling binaries, libraries, and plugins with sharun/lib4bin..."
env SHARUN="$SHARUN_PATH" \
    "$SHARUN_PATH" lib4bin -p -k -s -d "$APPDIR" "${inputs[@]}"

# Use the host's Vulkan ICD configuration with the bundled Vulkan loader rather
# than lib4bin's rewritten ICD manifests. Vulkan is optional for GTK (OpenGL
# rendering and VA-API encoding use the bundled drivers above).
rm -rf "$APPDIR/share/vulkan"

# Recreate DRI symlinks (e.g. iris_dri.so, radeonsi_dri.so) pointing to the real
# driver files already bundled in shared/lib and shared/lib/dri.
mkdir -p "$APPDIR/shared/lib/dri"
for dri_link in "$LIB_DIR"/dri/*.so; do
    [ -L "$dri_link" ] || continue
    ln -sf "$(readlink "$dri_link")" "$APPDIR/shared/lib/dri/$(basename "$dri_link")"
done

# Merge staged application data (icons, translations, schemas, metainfo, desktop).
mkdir -p "$APPDIR/share"
cp -a "$STAGE_DIR/usr/share/." "$APPDIR/share/"

# Remove the native D-Bus activation service from the AppDir copy: its Exec path
# is /usr/bin/kooha, which does not point at the AppImage. AppRun-launched
# instances still own the D-Bus name while running.
rm -f "$APPDIR/share/dbus-1/services/$APP_ID.service"

# Bundle GTK and Libadwaita translation catalogs alongside Kooha's.
for domain in gtk40.mo libadwaita.mo; do
    for file in /usr/share/locale/*/LC_MESSAGES/"$domain"; do
        [ -f "$file" ] || continue
        lang="$(basename "$(dirname "$(dirname "$file")")")"
        dest_dir="$APPDIR/share/locale/$lang/LC_MESSAGES"
        mkdir -p "$dest_dir"
        cp -f "$file" "$dest_dir/$domain"
    done
done

# Ensure icon themes can be found even on minimal host systems.
mkdir -p "$APPDIR/share/icons/hicolor"
if [ -f /usr/share/icons/hicolor/index.theme ]; then
    cp -f /usr/share/icons/hicolor/index.theme "$APPDIR/share/icons/hicolor/index.theme"
fi
if [ -d /usr/share/icons/Adwaita ] && [ ! -d "$APPDIR/share/icons/Adwaita" ]; then
    cp -a /usr/share/icons/Adwaita "$APPDIR/share/icons/Adwaita"
fi

# Normalize GDK Pixbuf loader cache entries to filenames relative to loaders/.
mapfile -t pixbuf_caches < <(find "$APPDIR/shared/lib" -name loaders.cache -type f)
if [ "${#pixbuf_caches[@]}" -eq 0 ]; then
    echo "GDK Pixbuf loaders.cache was not bundled." >&2
    exit 1
fi
for cache in "${pixbuf_caches[@]}"; do
    sed -i -E 's|"/[^"]*/([^/"]+)"|"\1"|g' "$cache"
done

# Normalize Glycin loader Exec paths to bare names (resolved through PATH) and
# verify each loader binary is present and executable in AppDir/bin.
mapfile -t glycin_confs < <(find "$APPDIR/share/glycin-loaders" -name '*.conf' -type f)
if [ "${#glycin_confs[@]}" -eq 0 ]; then
    echo "Glycin loader configuration was not bundled." >&2
    exit 1
fi
for conf in "${glycin_confs[@]}"; do
    sed -i -E 's|^Exec=.*/([^/]+)$|Exec=\1|' "$conf"
done
while IFS= read -r exec_name; do
    [ -n "$exec_name" ] || continue
    if [ ! -x "$APPDIR/bin/$exec_name" ]; then
        echo "Glycin loader missing from AppDir/bin: $exec_name" >&2
        exit 1
    fi
done < <(sed -n 's/^Exec=//p' "$APPDIR"/share/glycin-loaders/*/conf.d/*.conf | sort -u)

# Compile all schemas (Kooha's plus GTK/system schemas) into one cache.
glib-compile-schemas "$APPDIR/share/glib-2.0/schemas"

# Install AppRun, environment helper, .env, desktop file, and icon.
cp "$SOURCE_ROOT/build-aux/appimage/AppRun" "$APPDIR/AppRun"
chmod 755 "$APPDIR/AppRun"
cp "$SOURCE_ROOT/build-aux/appimage/appimage-env.sh" "$APPDIR/appimage-env.sh"
chmod 644 "$APPDIR/appimage-env.sh"
printf 'unset GSETTINGS_SCHEMA_DIR\n' > "$APPDIR/.env"

cp "$STAGE_DIR/usr/share/applications/$APP_ID.desktop" "$APPDIR/$APP_ID.desktop"
sed -i 's/^DBusActivatable=.*/DBusActivatable=false/' "$APPDIR/$APP_ID.desktop"
grep -q '^DBusActivatable=false$' "$APPDIR/$APP_ID.desktop"
desktop-file-validate "$APPDIR/$APP_ID.desktop"

cp "$STAGE_DIR/usr/share/icons/hicolor/scalable/apps/$APP_ID.svg" "$APPDIR/$APP_ID.svg"
cp "$APPDIR/$APP_ID.svg" "$APPDIR/.DirIcon"

# Glycin runs bwrap from PATH when checking sandbox availability. Bundled AppDir
# loaders cannot run inside bwrap's /usr-only mount namespace, so signal via
# SIGSYS that bwrap sandboxing is unavailable. This selects Glycin's built-in
# HostBwrapSyscallsBlocked -> NotSandboxed fallback without touching system bwrap.
cat > "$APPDIR/bin/bwrap" <<'EOF'
#!/bin/sh
kill -SYS $$
EOF
chmod 755 "$APPDIR/bin/bwrap"

# Run smoke tests before removing temporary test tools from the AppDir.
"$SOURCE_ROOT/build-aux/appimage/smoke-test.sh" "$APPDIR"

rm -f \
    "$APPDIR/bin/gst-inspect-1.0" \
    "$APPDIR/shared/bin/gst-inspect-1.0" \
    "$APPDIR/bin/gst-launch-1.0" \
    "$APPDIR/shared/bin/gst-launch-1.0" \
    "$APPDIR/bin/image-check" \
    "$APPDIR/shared/bin/image-check"

mapfile -t broken_links < <(find "$APPDIR" -xtype l)
if [ "${#broken_links[@]}" -gt 0 ]; then
    printf 'AppDir contains broken symbolic link: %s\n' "${broken_links[@]}" >&2
    exit 1
fi

# Build a standard SquashFS AppImage with embedded update information.
REPO="${GITHUB_REPOSITORY:-SeaDve/Kooha}"
REPO_OWNER="${REPO%/*}"
REPO_NAME="${REPO#*/}"
UPDATE_INFO="${UPDATE_INFO:-gh-releases-zsync|${REPO_OWNER}|${REPO_NAME}|latest|*-${ARCH}.AppImage.zsync}"
APPIMAGE_NAME="Kooha-${VERSION}-${ARCH}.AppImage"
APPIMAGE_PATH="$OUTDIR/$APPIMAGE_NAME"

rm -f "$APPIMAGE_PATH" "$APPIMAGE_PATH.zsync"
echo "Creating $APPIMAGE_PATH..."
env -u APPDIR -u SHARUN_DIR -u LD_LIBRARY_PATH \
    "$APPIMAGETOOL_PATH" --appimage-extract-and-run \
    --runtime-file "$RUNTIME_PATH" \
    --comp=zstd \
    --no-appstream \
    --updateinformation "$UPDATE_INFO" \
    "$APPDIR" "$APPIMAGE_PATH"

if [ ! -f "$APPIMAGE_PATH.zsync" ]; then
    (cd "$OUTDIR" && zsyncmake -u "$APPIMAGE_NAME" -o "$APPIMAGE_NAME.zsync" "$APPIMAGE_NAME")
fi

(cd "$OUTDIR" && sha256sum "$APPIMAGE_NAME" > "$APPIMAGE_NAME.sha256sum")

echo "AppImage built successfully:"
ls -lh "$APPIMAGE_PATH" "$APPIMAGE_PATH.zsync" "$APPIMAGE_PATH.sha256sum"
