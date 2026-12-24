# shellcheck shell=sh
# Environment shared by AppRun and AppDir smoke tests. Expects APPDIR to be set.

SHARUN_DIR="$APPDIR"
export SHARUN_DIR

PATH="$APPDIR/bin:$PATH"
export PATH

# Keep AppDir data ahead of host data directories (icons, schemas, MIME info).
XDG_DATA_DIRS="$APPDIR/share${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
export XDG_DATA_DIRS

# Only load GStreamer plugins built against the bundled GStreamer version.
GST_PLUGIN_DIR="$APPDIR/shared/lib/gstreamer-1.0"
GST_PLUGIN_SYSTEM_PATH_1_0="$GST_PLUGIN_DIR"
export GST_PLUGIN_SYSTEM_PATH_1_0
GST_PLUGIN_SYSTEM_PATH="$GST_PLUGIN_DIR"
export GST_PLUGIN_SYSTEM_PATH
GST_PLUGIN_PATH_1_0="$GST_PLUGIN_DIR"
export GST_PLUGIN_PATH_1_0
GST_PLUGIN_PATH="$GST_PLUGIN_DIR"
export GST_PLUGIN_PATH

GST_PLUGIN_SCANNER="$APPDIR/bin/gst-plugin-scanner"
export GST_PLUGIN_SCANNER
GST_PLUGIN_SCANNER_1_0="$GST_PLUGIN_SCANNER"
export GST_PLUGIN_SCANNER_1_0

# Prefer bundled VA drivers while allowing host-specific drivers as fallback
# (sharun prepends the bundled dri directory to LIBVA_DRIVERS_PATH).
LIBVA_DRIVERS_PATH="${LIBVA_DRIVERS_PATH:-/usr/lib/x86_64-linux-gnu/dri:/usr/lib64/dri:/usr/lib/dri}"
export LIBVA_DRIVERS_PATH

# PipeWire SPA plugins (audio/video format conversion for pipewiresrc).
if [ -d "$APPDIR/shared/lib/spa-0.2" ]; then
    SPA_PLUGIN_DIR="$APPDIR/shared/lib/spa-0.2"
    export SPA_PLUGIN_DIR
fi

# Glycin spawns loaders with a cleared environment, so conf.d files need absolute
# Exec paths into the current AppDir. Generate them into a writable directory
# ($1), because AppImage mount points are only known at runtime.
setup_glycin_config() {
    _glycin_root="$1"
    mkdir -p "$_glycin_root"
    cp -R "$APPDIR/share/glycin-loaders" "$_glycin_root/glycin-loaders"

    for _glycin_conf in "$_glycin_root"/glycin-loaders/*/conf.d/*.conf; do
        [ -f "$_glycin_conf" ] || continue
        while IFS= read -r _glycin_line || [ -n "$_glycin_line" ]; do
            case "$_glycin_line" in
                Exec=*)
                    _glycin_name="${_glycin_line#Exec=}"
                    printf 'Exec=%s\n' "$APPDIR/bin/$_glycin_name"
                    ;;
                *)
                    printf '%s\n' "$_glycin_line"
                    ;;
            esac
        done < "$_glycin_conf" > "$_glycin_conf.tmp"
        mv -f "$_glycin_conf.tmp" "$_glycin_conf"
    done
}

TEXTDOMAINDIR="$APPDIR/share/locale"
export TEXTDOMAINDIR
