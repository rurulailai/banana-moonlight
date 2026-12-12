#!/bin/sh
#
# Check that a configured BananaOS build tree really enables Moonlight and the
# parts it needs. Run it after the defconfig step, before the long build, so a
# typo in a symbol name fails in seconds instead of an hour.
#
#   sh scripts/check-config.sh output/rgds/.config

set -eu

cfg=${1:?usage: check-config.sh <output/<board>/.config>}
[ -f "$cfg" ] || {
	echo "error: $cfg not found (did the defconfig step run?)" >&2
	exit 1
}

missing=0
for sym in \
	BR2_PACKAGE_MOONLIGHT \
	BR2_PACKAGE_QT5BASE \
	BR2_PACKAGE_QT5BASE_GUI \
	BR2_PACKAGE_QT5DECLARATIVE \
	BR2_PACKAGE_QT5QUICKCONTROLS2 \
	BR2_PACKAGE_QT5SVG \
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

# eglfs is the Qt platform plugin the launcher asks for. Its Kconfig symbol
# name is not stable across Buildroot releases, so this is a warning: if it is
# absent, run `make menuconfig` and look under Qt5 gui module.
if grep -q '^BR2_PACKAGE_QT5BASE_EGLFS=y$' "$cfg"; then
	echo "ok      BR2_PACKAGE_QT5BASE_EGLFS"
else
	echo "WARN    BR2_PACKAGE_QT5BASE_EGLFS is not set:"
	echo "        Qt would have no eglfs platform plugin and the launcher's"
	echo "        QT_QPA_PLATFORM=eglfs would fail. Check the symbol name in"
	echo "        menuconfig (Qt5 gui module > eglfs)."
fi

if [ "$missing" -ne 0 ]; then
	echo
	echo "error: $missing required option(s) are missing from $cfg" >&2
	exit 1
fi

echo
echo "ok: $cfg enables Moonlight and its dependencies"
