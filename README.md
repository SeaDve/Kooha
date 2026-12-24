<h1 align="center">
  <img alt="Kooha" src="data/icons/io.github.seadve.Kooha.svg" width="192" height="192"/>
  <br>
  Kooha
</h1>

<p align="center">
  <strong>Elegantly record your screen</strong>
</p>

<p align="center">
  <a href="https://flathub.org/apps/details/io.github.seadve.Kooha">
    <img alt="Download on Flathub" src="https://flathub.org/api/badge?svg&locale=en&light" width="200"/>
  </a>
  <br>
  <a href="https://seadve.github.io/donate/">
    <img alt="Donate" src="https://img.shields.io/badge/%E2%9D%A4-donate-yellow?style=for-the-badge"/>
  </a>
</p>

<br>

<p align="center">
  <a href="https://hosted.weblate.org/engage/seadve/">
    <img alt="Translation status" src="https://hosted.weblate.org/widgets/seadve/-/kooha/svg-badge.svg"/>
  </a>
  <a href="https://flathub.org/apps/details/io.github.seadve.Kooha">
    <img alt="Flathub downloads" src="https://img.shields.io/badge/dynamic/json?color=informational&label=downloads&logo=flathub&logoColor=white&query=%24.installs_total&url=https%3A%2F%2Fflathub.org%2Fapi%2Fv2%2Fstats%2Fio.github.seadve.Kooha"/>
  </a>
  <a href="https://github.com/SeaDve/Kooha/actions/workflows/ci.yml">
    <img alt="CI status" src="https://github.com/SeaDve/Kooha/actions/workflows/ci.yml/badge.svg"/>
  </a>
</p>

<p align="center">
  <img src="data/screenshots/preview.png" alt="Preview"/>
</p>

Capture your screen in an intuitive and straightforward way without distractions.

Kooha is a simple screen recorder with a minimal interface. You can simply click
the record button without having to configure a bunch of settings.

The main features of Kooha include the following:
* 🎙️ Record microphone, desktop audio, or both at the same time
* 📼 Support for WebM, MP4, GIF, and Matroska formats
* 🖥️ Select a monitor or a portion of the screen to record
* 🛠️ Configurable saving location, pointer visibility, frame rate, and delay
* 🚀 Experimental hardware-accelerated encoding

## 😕 It Doesn't Work

There are many possibilities on why it may not be working. You may not have
the runtime requirements mentioned below installed, or your distro doesn't
support it. For troubleshooting purposes, the [screencast compatibility page](https://github.com/emersion/xdg-desktop-portal-wlr/wiki/Screencast-Compatibility)
of `xdg-desktop-portal-wlr` wiki may help determine if your distro
has support for it out of the box. If it does, but it still doesn't work, you
can also check for the [troubleshooting checklist](https://github.com/emersion/xdg-desktop-portal-wlr/wiki/%22It-doesn't-work%22-Troubleshooting-Checklist).

## ⚙️ Experimental Features

These features are disabled by default due to stability issues and possible
performance degradation. However, they can be enabled manually by running Kooha
with `KOOHA_EXPERIMENTAL` env var set to `all` (e.g., `KOOHA_EXPERIMENTAL=all flatpak run io.github.seadve.Kooha`), or individually, by setting
`KOOHA_EXPERIMENTAL` to the following keys (e.g., `KOOHA_EXPERIMENTAL=experimental-formats,window-recording`):

| Feature                  | Description                                                             | Issues                    |
| ------------------------ | ----------------------------------------------------------------------- | ------------------------- |
| `all`                    | Enables all experimental features                                       | -                         |
| `experimental-formats`   | Enables other codecs (e.g., hardware-accelerate encoders, VP9, and AV1) | Stability                 |
| `multiple-video-sources` | Enables recording multiple monitor or windows                           | Stability and performance |
| `window-recording`       | Enables recording a specific window                                     | Flickering                |

## 📋 Runtime Requirements

* pipewire
* gstreamer-plugin-pipewire
* xdg-desktop-portal
* xdg-desktop-portal-(e.g., gtk, kde, wlr)

Note that Kooha captures audio through PulseAudio (`pulsesrc`), so a PulseAudio
server or `pipewire-pulse` must also be running.

## 📦 AppImage

CI-built AppImages for `x86_64` are attached to
[GitHub Releases](https://github.com/SeaDve/Kooha/releases) and can also be
downloaded as workflow artifacts from GitHub Actions runs.

Download `Kooha-<version>-x86_64.AppImage` and run it:

```shell
chmod +x Kooha-*-x86_64.AppImage
./Kooha-*-x86_64.AppImage
```

If FUSE is unavailable or restricted on your system (for example in containers
without `/dev/fuse`), run without mounting:

```shell
./Kooha-*-x86_64.AppImage --appimage-extract-and-run
```

GTK, Libadwaita, GStreamer (including `pipewiresrc` and required plugins/codecs),
and PipeWire client libraries are bundled in the AppImage, so host GStreamer
plugin packages such as `gstreamer-plugin-pipewire` are not required. PipeWire
and `xdg-desktop-portal` (with a desktop portal backend) must still be provided
by your host system because Kooha uses them through your session's D-Bus and
PipeWire sockets. Audio capture uses `pulsesrc` and `pulsedeviceprovider`, which
connect to the host PulseAudio or `pipewire-pulse` socket.

For menu integration, use a tool such as
[AppImageLauncher](https://github.com/TheAssassin/AppImageLauncher). Inside the
AppDir, `DBusActivatable` is set to `false` so desktop launchers execute the
AppImage directly instead of trying to start an uninstalled `/usr/bin/kooha`.
D-Bus activation from notifications when Kooha is not already running is not
supported unless a service file is configured manually.

Glycin image decoders bundled in the AppImage run without Glycin's `bwrap`
sandbox (Glycin's sandbox only bind-mounts host `/usr`, which does not contain
AppImage mount paths). A `WARNING: Glycin running without sandbox.` message on
stderr is therefore expected.

### Building the AppImage locally

The easiest way to build the AppImage locally is with Docker (or Podman):

```shell
./build-aux/appimage/build-in-container.sh
```

This builds an Ubuntu 26.04 builder image (matching Kooha's GTK 4.15+,
Libadwaita 1.9+, and Rust 1.90+ requirements), builds and bundles Kooha with
pinned and checksum-verified `sharun` and `appimagetool` binaries, and runs
smoke tests plus a portability test inside a minimal Ubuntu 24.04 container.

Output files are written to `build/appimage-release/`:

* `Kooha-<version>-x86_64.AppImage`
* `Kooha-<version>-x86_64.AppImage.zsync` (for delta updates)
* `Kooha-<version>-x86_64.AppImage.sha256sum`

Useful environment variables:

* `CONTAINER_ENGINE=podman` — use Podman instead of Docker
* `SKIP_PORTABILITY_TEST=1` — skip the minimal Ubuntu 24.04 container test
* `OUTDIR=/path/to/output` — override the output directory

Intermediate build artifacts and Cargo downloads are cached in the
`kooha-appimage-build-cache` container volume. Remove that volume to force a
clean rebuild.

### Releases with AppImages

The [AppImage workflow](.github/workflows/appimage.yml) runs on pull requests,
manual workflow dispatches, and when a GitHub Release is published. When a
GitHub Release is published, its tag must match the version in `meson.build`
(e.g., tag `v2.3.2` for version `2.3.2`); the workflow then attaches the tested
AppImage, its `.zsync` file, and its `.sha256sum` file to that release.

## 🏗️ Building from source

### GNOME Builder

GNOME Builder is the environment used for developing this application.
It can use Flatpak manifests to create a consistent building and running
environment cross-distro. Thus, it is highly recommended you use it.

1. Download [GNOME Builder](https://flathub.org/apps/details/org.gnome.Builder).
2. In Builder, click the "Clone Repository" button at the bottom, using `https://github.com/SeaDve/Kooha.git` as the URL.
3. Click the build button at the top once the project is loaded.

### Meson

#### Prerequisites

The following packages are required to build Kooha:

* meson
* ninja
* appstreamcli (for checks)
* cargo
* x264 (for MP4)
* gstreamer
* gstreamer-plugins-base
* gstreamer-plugins-ugly (for MP4)
* gstreamer-plugins-bad (for VA encoders)
* glib2
* gtk4
* libadwaita

#### Build Instruction

```shell
git clone https://github.com/SeaDve/Kooha.git
cd Kooha
meson _build --prefix=/usr/local
ninja -C _build install
```

## 📦 Third-Party Packages

Unlike Flatpak, take note that these packages are not officially supported by the developer.

### Repology

You can also check out other third-party packages on [Repology](https://repology.org/project/kooha/versions).

## 🙌 Help translate Kooha

You can help Kooha translate into your native language. If you find any typos
or think you can improve a translation, you can use the [Weblate](https://hosted.weblate.org/engage/seadve/) platform.

## ☕ Support me and the project

Kooha is free and will always be for everyone to use. If you like the project and
would like to support it, you may donate [here](https://seadve.github.io/donate/).

## 💝 Acknowledgment

I would like to express my gratitude to the [contributors](https://github.com/SeaDve/Kooha/graphs/contributors)
and [translators](https://hosted.weblate.org/engage/seadve/) of the project.

I would also like to thank the open-source software projects, libraries, and APIs that were
used in developing this app, such as GStreamer, GTK, LibAdwaita, and many others, for making Kooha possible.

I would also like to acknowledge [RecApp](https://github.com/amikha1lov/RecApp), which greatly inspired the creation of Kooha,
as well as [GNOME Screenshot](https://gitlab.gnome.org/GNOME/gnome-screenshot), which served as a reference for Kooha's icon
design.
