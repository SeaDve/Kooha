FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    adwaita-icon-theme \
    appstream \
    binutils \
    build-essential \
    ca-certificates \
    cargo \
    curl \
    dbus-daemon \
    desktop-file-utils \
    file \
    fontconfig \
    fonts-dejavu-core \
    gettext \
    git \
    glib-networking \
    glycin-loaders \
    gtk-update-icon-cache \
    hicolor-icon-theme \
    ibus-gtk4 \
    libadwaita-1-dev \
    libdrm-dev \
    libgbm-dev \
    libglib2.0-dev \
    libgstreamer-plugins-base1.0-dev \
    libgstreamer1.0-dev \
    libgtk-4-dev \
    librsvg2-common \
    meson \
    patchelf \
    python3 \
    rust-clippy \
    rustc \
    rustfmt \
    squashfs-tools \
    xfonts-base \
    xauth \
    xvfb \
    zsync \
    # GStreamer runtime plugins and libraries bundled into the AppDir
    gstreamer1.0-gl \
    gstreamer1.0-pipewire \
    gstreamer1.0-plugins-bad \
    gstreamer1.0-plugins-base \
    gstreamer1.0-plugins-good \
    gstreamer1.0-plugins-ugly \
    gstreamer1.0-tools \
    libspa-0.2-modules \
    intel-media-va-driver \
    libgl1-mesa-dri \
    libegl-mesa0 \
    libglx-mesa0 \
    mesa-va-drivers \
    && rm -rf /var/lib/apt/lists/*

# Provide the GLES dispatch library (dlopen'd by libepoxy/GStreamer GL) and
# locale charmaps for bundled glibc locale handling (separate cached layer).
RUN apt-get update && apt-get install -y --no-install-recommends libgles2 locales \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work/src
