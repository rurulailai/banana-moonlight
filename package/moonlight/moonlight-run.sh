#!/bin/sh
#
# BananaOS launcher for Moonlight.
#
# Called from the Ports/Apps side of the menu (banana-ui releases display,
# input and audio before starting a game, which is exactly what a KMS app
# needs). Everything it writes goes to the writable data partition: / is a
# read-only squashfs.
#
# Debugging from the console (M1/M2 in the port README):
#   MOONLIGHT_DEBUG=1 /usr/bin/moonlight-run
# keeps stdout/stderr on the terminal and skips the log redirect.

set -u

DATA=/data/moonlight
mkdir -p "$DATA/config" "$DATA/cache" "$DATA/state"

# Qt's QStandardPaths honours these; without them it would try to write under
# /root/.config on the read-only root filesystem.
export XDG_CONFIG_HOME="$DATA/config"
export XDG_CACHE_HOME="$DATA/cache"
export XDG_DATA_HOME="$DATA/state"
export XDG_STATE_HOME="$DATA/state"

# UI: Qt's eglfs platform, KMS/GBM backend on the RG DS's main (top) panel.
export QT_QPA_PLATFORM=eglfs
export QT_QPA_EGLFS_INTEGRATION=eglfs_kms
export QT_QPA_EGLFS_ALWAYS_SET_MODE=0
# If card0 turns out to have no connector (RK3568 can enumerate a display-less
# card first), pin the correct one:
#   export QT_QPA_EGLFS_KMS_CONFIG=/etc/moonlight/eglfs_kms.json
#   { "device": "/dev/dri/card0", "outputs": [ { "name": "DSI-1" } ] }
# Output names come from `ls /sys/class/drm/` on the device.

# Moonlight: no desktop environment, treat the GPU as slow (cheap render path).
# Both are read by app/wm.cpp through Utils::getEnvironmentVariableOverride().
export HAS_DESKTOP_ENVIRONMENT=0
export GL_IS_SLOW=1

# Video: SDL2's kmsdrm driver, which must become DRM master for the stream.
export SDL_VIDEODRIVER=kmsdrm
export SDL_KMSDRM_REQUIRE_DRM_MASTER=1

if [ "${MOONLIGHT_DEBUG:-0}" = "1" ]; then
	exec /usr/bin/moonlight "$@"
fi

exec /usr/bin/moonlight "$@" >>"$DATA/moonlight.log" 2>&1
