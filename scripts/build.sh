#!/usr/bin/env bash
# build.sh — build sfp-noirq.ko against a specific OpenWrt release/target using
# the official OpenWrt SDK. Runs on a Linux build host (x86_64). No root needed.
#
# It NEVER stores router credentials; if you use --router to auto-detect the
# kernel/target, plain ssh is used (set up an ssh key or ssh config yourself).
#
# Usage:
#   ./build.sh --version 25.12.5 --target mediatek/filogic
#   ./build.sh --router root@192.168.1.1        # auto-detect version + target
#
# Output: prints the path to the built .ko (also copied to ./out/).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${SFP_NOIRQ_WORK:-$REPO/.build}"
VERSION="" TARGET="" ROUTER=""

while [ $# -gt 0 ]; do
	case "$1" in
		--version) VERSION="$2"; shift 2;;
		--target)  TARGET="$2";  shift 2;;
		--router)  ROUTER="$2";  shift 2;;
		*) echo "unknown arg: $1" >&2; exit 2;;
	esac
done

if [ -n "$ROUTER" ]; then
	info=$(ssh -o BatchMode=yes "$ROUTER" '. /etc/openwrt_release; printf "%s %s" "$DISTRIB_RELEASE" "$DISTRIB_TARGET"')
	VERSION="${VERSION:-${info% *}}"
	TARGET="${TARGET:-${info#* }}"
fi
: "${VERSION:?--version or --router required}"
: "${TARGET:?--target or --router required}"
echo ">> OpenWrt $VERSION, target $TARGET"

SDKDIR="$WORK/sdk-$VERSION-${TARGET//\//_}"
if [ ! -d "$SDKDIR" ]; then
	URL="https://downloads.openwrt.org/releases/$VERSION/targets/$TARGET/"
	F=$(curl -fsSL "$URL" | grep -oE 'openwrt-sdk-[^"]*\.tar\.(zst|xz)' | head -1)
	[ -n "$F" ] || { echo "!! no SDK found at $URL" >&2; exit 1; }
	echo ">> downloading SDK: $F"
	mkdir -p "$SDKDIR"
	curl -fsSL "$URL$F" -o "$WORK/$F"
	case "$F" in
		*.zst) tar --use-compress-program=unzstd -xf "$WORK/$F" -C "$SDKDIR" --strip-components=1;;
		*.xz)  tar -xJf "$WORK/$F" -C "$SDKDIR" --strip-components=1;;
	esac
fi

# assemble the package from the single source of truth (src/)
PKG="$SDKDIR/package/sfp-noirq"
rm -rf "$PKG"; mkdir -p "$PKG/src"
cp "$REPO/openwrt-package/sfp-noirq/Makefile" "$PKG/Makefile"
cp "$REPO"/src/* "$PKG/src/"

echo ">> compiling ..."
( cd "$SDKDIR" && make defconfig >/dev/null 2>&1 && make package/sfp-noirq/compile >/dev/null 2>&1 )

KO=$(find "$SDKDIR/build_dir" -name sfp-noirq.ko | head -1)
[ -n "$KO" ] || { echo "!! build produced no .ko" >&2; exit 1; }
VM=$(grep -a -o 'vermagic=[0-9][0-9.]*' "$KO" | head -1 | cut -d= -f2)
mkdir -p "$REPO/out"
cp "$KO" "$REPO/out/sfp-noirq-$VM.ko"
echo ">> built for vermagic $VM"
echo "$REPO/out/sfp-noirq-$VM.ko"
