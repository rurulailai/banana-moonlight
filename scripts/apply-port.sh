#!/bin/sh
#
# Apply the Moonlight port to a BananaLinux checkout.
#
#   sh scripts/apply-port.sh <BananaLinux checkout> [port root]
#
# What it does, in the same three places a human contributor would touch:
#   1. copies package/moonlight into buildroot/package/
#      (buildroot/external.mk includes package/*/*.mk automatically)
#   2. inserts one source line into buildroot/Config.in, inside menu "Banana"
#   3. appends the BR2_* lines from defconfig.fragment to every
#      buildroot/configs/banana_*_defconfig, so both handhelds get it
#
# Idempotent: running it twice changes nothing.

set -eu

BANANA_DIR=${1:?usage: apply-port.sh <BananaLinux checkout> [port root]}
PORT_DIR=${2:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}

[ -d "$BANANA_DIR/buildroot/package" ] || {
	echo "error: $BANANA_DIR does not look like a BananaLinux checkout" >&2
	exit 1
}
[ -d "$PORT_DIR/package/moonlight" ] || {
	echo "error: $PORT_DIR/package/moonlight is missing" >&2
	exit 1
}

# 1. the package
rm -rf "$BANANA_DIR/buildroot/package/moonlight"
cp -R "$PORT_DIR/package/moonlight" "$BANANA_DIR/buildroot/package/moonlight"
echo "installed buildroot/package/moonlight"

# 2. buildroot/Config.in
python3 - "$BANANA_DIR/buildroot/Config.in" <<'PY'
import sys

path = sys.argv[1]
want = 'source "$BR2_EXTERNAL_BANANA_PATH/package/moonlight/Config.in"'

with open(path, encoding="utf-8") as f:
    lines = f.readlines()

if any("package/moonlight/Config.in" in line for line in lines):
    print("Config.in: already patched")
    raise SystemExit(0)

out = []
patched = False
for line in lines:
    out.append(line)
    if not patched and line.strip() == 'menu "Banana"':
        out.append(want + "\n")
        patched = True

if not patched:
    sys.exit('error: menu "Banana" not found in buildroot/Config.in')

with open(path, "w", encoding="utf-8") as f:
    f.writelines(out)
print("Config.in: patched")
PY

# 3. defconfigs. Only BR2_* assignments go in: comments in the fragment are
#    documentation for humans and would just be noise inside a defconfig.
FRAGMENT="$PORT_DIR/defconfig.fragment"
[ -f "$FRAGMENT" ] || {
	echo "error: $FRAGMENT is missing" >&2
	exit 1
}

count=$(grep -cE '^BR2_[A-Z0-9_]+=y$' "$FRAGMENT")
for defconfig in "$BANANA_DIR"/buildroot/configs/banana_*_defconfig; do
	[ -f "$defconfig" ] || continue
	if grep -q '^BR2_PACKAGE_MOONLIGHT=y$' "$defconfig"; then
		echo "$(basename "$defconfig"): already has Moonlight"
		continue
	fi
	grep -E '^BR2_[A-Z0-9_]+=y$' "$FRAGMENT" >>"$defconfig"
	echo "$(basename "$defconfig"): appended $count options"
done

echo
echo "next: make moonlight-rgds   # Moonlight and its dependencies only"
echo "      make rgds             # full flashable image"
