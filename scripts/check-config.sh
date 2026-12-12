#!/bin/sh
#
# Check that a configured BananaOS build tree really enables Moonlight and the
# parts it needs. Run it after the defconfig step, before the long build, so a
# wrong symbol name fails in seconds instead of an hour.
#
#   sh scripts/check-config.sh output/rgds/.config
#
# The list below is what Buildroot 2026.02.3 actually defines; Qt5 symbols only
# exist once BR2_PACKAGE_QT5 (the menuconfig) is on, which is the trap the first
# CI run fell into.

set -eu

cfg=${1:?usage: check-config.sh <output/<board>/.config>}
[ -f "$cfg" ] || {
	echo "error: $cfg not found (did the defconfig step run?)" >&2
	exit 1
}

missing=0
for sym in \
	BR2_PACKAGE_MOONLIGHT \
	BR2_PACKAGE_QT5 \
	BR2_PACKAGE_QT5BASE \
	BR2_PACKAGE_QT5BASE_GUI \
	BR2_PACKAGE_QT5BASE_EGLFS \
	BR2_PACKAGE_QT5BASE_OPENGL \
	BR2_PACKAGE_QT5BASE_OPENGL_ES2 \
	BR2_PACKAGE_QT5DECLARATIVE \
	BR2_PACKAGE_QT5QUICKCONTROLS2 \
	BR2_PACKAGE_QT5SVG \
	BR2_PACKAGE_QT5GRAPHICALEFFECTS \
	BR2_PACKAGE_SDL2 \
	BR2_PACKAGE_SDL2_TTF \
	BR2_PACKAGE_FFMPEG \
	BR2_PACKAGE_LIBDRM
do
	if grep -q "^${sym}=y$" "$cfg"; then
		echo "ok      $sym"
	else
		echo "MISSING $sym"
		missing=$((missing + 1))
	fi
done

# eglfs needs EGL from Mesa; libGLES then decides which GL API Qt picks.
for sym in BR2_PACKAGE_HAS_LIBEGL BR2_PACKAGE_HAS_LIBGLES BR2_PACKAGE_HAS_LIBGBM; do
	if grep -q "^${sym}=y$" "$cfg"; then
		echo "ok      $sym"
	else
		echo "MISSING $sym"
		missing=$((missing + 1))
	fi
done

# Report what the build will actually link against; not fatal, just evidence.
me=$(grep -E '^BR2_PACKAGE_MESA3D[A-Z0-9_]*=y$' "$cfg" || true)
if [ -n "$me" ]; then
	echo "mesa    $(echo "$me" | tr '\n' ' ')"
else
	echo "WARN    no BR2_PACKAGE_MESA3D* option is on: Qt has no GL backend"
fi

if [ "$missing" -ne 0 ]; then
	echo
	echo "error: $missing required option(s) are missing from $cfg" >&2
	echo "hint: Qt5 symbols are only defined when BR2_PACKAGE_QT5=y is in the" >&2
	echo "      defconfig. Check the applied-config artifact for the rest." >&2
	exit 1
fi

echo
echo "ok: $cfg enables Moonlight and its dependencies"
