#!/bin/sh
#
# Moonlight, self-contained port bundle for a handheld that already runs
# BananaOS. Nothing under / (the read-only squashfs) is touched: everything this
# needs sits next to this script in bin/, lib/, plugins/ and qml/, and everything
# it writes goes to the writable data partition.
#
# Usage, once the bundle folder is on the card:
#   sh moonlight.sh                 # from the menu / a shell
#   MOONLIGHT_DEBUG=1 sh moonlight.sh   # keep stdout on the terminal
#
# The bundle carries Qt5, its QML modules, the eglfs platform plugin and opus.
# FFmpeg, SDL2, SDL2_ttf, Mesa (libEGL/libGLESv2/libgbm), libdrm and OpenSSL are
# taken from the firmware, which already ships them for RetroArch.

set -u

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

DATA=${MOONLIGHT_DATA:-/data/moonlight}
mkdir -p "$DATA/config" "$DATA/cache" "$DATA/state" 2>/dev/null || true

# Qt and the binary come from the bundle first, the firmware second.
export LD_LIBRARY_PATH="$DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export QT_PLUGIN_PATH="$DIR/plugins"
export QML2_IMPORT_PATH="$DIR/qml"
export QML_IMPORT_PATH="$DIR/qml"
# Qt is built without fontconfig here, so point its basic font database at the
# fonts shipped next to this script.
export QT_QPA_FONTDIR="$DIR/fonts"

# Keep configuration and logs off the read-only root filesystem.
export XDG_CONFIG_HOME="$DATA/config"
export XDG_CACHE_HOME="$DATA/cache"
export XDG_DATA_HOME="$DATA/state"
export XDG_STATE_HOME="$DATA/state"

# UI: Qt's eglfs platform on DRM/KMS, no X11/Wayland involved.
export QT_QPA_PLATFORM=${QT_QPA_PLATFORM:-eglfs}
export QT_QPA_EGLFS_INTEGRATION=${QT_QPA_EGLFS_INTEGRATION:-eglfs_kms}
export QT_QPA_EGLFS_ALWAYS_SET_MODE=0

# Moonlight: no desktop environment, GPU treated as slow (cheap render path).
export HAS_DESKTOP_ENVIRONMENT=0
export GL_IS_SLOW=1

# Video: SDL2's kmsdrm driver, which must become DRM master for a stream.
export SDL_VIDEODRIVER=kmsdrm
export SDL_KMSDRM_REQUIRE_DRM_MASTER=1

if [ "${MOONLIGHT_DEBUG:-0}" = "1" ]; then
	exec "$DIR/bin/moonlight" "$@"
fi

exec "$DIR/bin/moonlight" "$@" >>"$DATA/moonlight.log" 2>&1
