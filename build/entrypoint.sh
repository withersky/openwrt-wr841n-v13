#!/bin/bash
set -euo pipefail

SRC="${SRC:-/src}"
OUT="${OUT:-/out}"
BUILD_ROOT="${BUILD_ROOT:-/build}"
OPENWRT_VERSION="${OPENWRT_VERSION:-v25.12.7}"
LIMIT=$((7808 * 1024))
BUILD_LOG="${BUILD_ROOT}/build.log"

log() {
	printf '\n==> %s\n' "$*"
}

fail() {
	printf 'ERROR: %s\n' "$*" >&2
	exit 1
}

# Root phase: prepare ephemeral build directory, run build as non-root,
# copy artifacts to the mounted output directory, then exit. The container
# itself is removed by `docker run --rm`.
if [ "$(id -u)" = "0" ]; then
	uid="${LOCAL_UID:-1000}"
	gid="${LOCAL_GID:-1000}"

	builder_uid="$(id -u builder)"
	builder_gid="$(id -g builder)"

	rm -rf "$BUILD_ROOT"
	mkdir -p "$BUILD_ROOT/out" "$OUT"
	chown -R builder:builder "$BUILD_ROOT"

	setpriv --reuid="$builder_uid" --regid="$builder_gid" --clear-groups \
		env HOME=/home/builder \
			SRC="$SRC" \
			OUT="$BUILD_ROOT/out" \
			BUILD_ROOT="$BUILD_ROOT" \
			OPENWRT_VERSION="$OPENWRT_VERSION" \
			JOBS="${JOBS:-}" \
			/entrypoint.sh build

	cp -af "$BUILD_ROOT/out/." "$OUT/"
	chown -R "$uid:$gid" "$OUT"
	log "Artifacts copied to $OUT"
	exit 0
fi

JOBS="${JOBS:-$(nproc)}"
OPENWRT_DIR="$BUILD_ROOT/openwrt"
mkdir -p "$OUT"

log "OpenWrt $OPENWRT_VERSION (jobs: $JOBS)"
log "Cloning OpenWrt $OPENWRT_VERSION"
git clone --depth 1 --branch "$OPENWRT_VERSION" \
	https://github.com/openwrt/openwrt.git "$OPENWRT_DIR" || {
	rm -rf "$OPENWRT_DIR"
	fail "failed to clone OpenWrt $OPENWRT_VERSION"
}

apply_patch() {
	repo="$1"
	patch_file="$2"

	if ! git -C "$repo" apply --check "$patch_file" >/dev/null 2>&1; then
		fail "patch does not apply cleanly: $patch_file"
	fi
	git -C "$repo" apply "$patch_file"
	log "Applied patch: $(basename "$patch_file")"
}

log "Applying USB DTS patch"
apply_patch "$OPENWRT_DIR" "$SRC/patches/001-enable-usb.patch"

log "Updating feeds"
cd "$OPENWRT_DIR"
./scripts/feeds update packages luci

log "Installing required feed packages"
./scripts/feeds install \
	luci-base luci-theme-openwrt luci-mod-network luci-mod-status \
	luci-mod-system luci-app-firewall luci-proto-ppp luci-proto-ipv6 \
	rpcd-mod-rrdns luci-app-wol \
	vsftpd zerotier etherwake

log "Applying vsftpd passive-ports patch"
apply_patch "$OPENWRT_DIR/feeds/packages" "$SRC/patches/002-vsftpd-passive-ports.patch"

log "Copying custom LuCI packages"
rm -rf "$OPENWRT_DIR/package/luci-app-zerotier"
cp -r "$SRC/package/luci-app-zerotier" "$OPENWRT_DIR/package/"

OPENWRT_FULL_VERSION="${OPENWRT_VERSION}"
if [ -f "$OPENWRT_DIR/include/version.mk" ]; then
    VER="$(grep '^OPENWRT_VERSION:=' "$OPENWRT_DIR/include/version.mk" | head -1 | cut -d'=' -f2- | tr -d "'" | xargs)"
    [ -n "$VER" ] && OPENWRT_FULL_VERSION="$VER"
fi
if [ -f "$OPENWRT_DIR/.version" ]; then
    REV="$(cat "$OPENWRT_DIR/.version")"
    OPENWRT_FULL_VERSION="${OPENWRT_FULL_VERSION}, ${REV}"
fi
log "OpenWrt full version: $OPENWRT_FULL_VERSION"

log "Copying firmware files overlay"
rm -rf "$OPENWRT_DIR/files"
cp -r "$SRC/files" "$OPENWRT_DIR/"

log "Setting build date in banner"
sed -i "s/{{BUILD_DATETIME}}/$(date -u +'%Y-%m-%d %H:%M UTC')/g; s/{{OPENWRT_FULL_VERSION}}/${OPENWRT_FULL_VERSION}/g" "$OPENWRT_DIR/files/etc/banner" "$OPENWRT_DIR/files/etc/config/system"

log "Configuring"
cp "$SRC/config.seed" "$OPENWRT_DIR/.config"
cd "$OPENWRT_DIR"
make defconfig

grep -q '^CONFIG_TARGET_ramips_mt76x8_DEVICE_tplink_tl-wr841n-v13=y' .config \
	|| fail "target device was not selected"
if grep -q '^CONFIG_PACKAGE_kmod-fs-ksmbd=y' .config || grep -q '^CONFIG_PACKAGE_ksmbd-server=y' .config; then
	fail "ksmbd must not be included"
fi
if grep -q '^CONFIG_PACKAGE_luci-theme-bootstrap=y' .config; then
	fail "luci-theme-bootstrap must not be included"
fi
grep -q '^CONFIG_PACKAGE_luci-base=y' .config || fail "luci-base was not selected"
grep -q '^CONFIG_KERNEL_SWAP=y' .config || fail "CONFIG_KERNEL_SWAP was not enabled (needed for zram on SMALL_FLASH target)"
grep -q '^CONFIG_KERNEL_ZRAM_DEF_COMP_LZORLE=y' .config || fail "lzo-rle zram compressor was not selected"

for sym in \
	CONFIG_PACKAGE_apk-mbedtls \
	CONFIG_PACKAGE_zerotier \
	CONFIG_PACKAGE_vsftpd \
	CONFIG_PACKAGE_zram-swap \
	CONFIG_PACKAGE_kmod-usb2 \
	CONFIG_PACKAGE_kmod-usb-storage \
	CONFIG_PACKAGE_kmod-usb-storage-uas \
	CONFIG_PACKAGE_kmod-fs-exfat \
	CONFIG_PACKAGE_kmod-fs-vfat \
	CONFIG_PACKAGE_block-mount \
	CONFIG_PACKAGE_luci-theme-openwrt \
	CONFIG_PACKAGE_uhttpd-mod-ubus \
	CONFIG_PACKAGE_luci-app-wol \
	CONFIG_PACKAGE_etherwake \
	CONFIG_PACKAGE_luci-app-zerotier; do
	grep -q "^${sym}=y" .config || fail "$sym was not selected"
done

log "Downloading sources"
attempt=1
downloaded=0
while [ "$attempt" -le 3 ]; do
	if make download -j"$JOBS"; then
		downloaded=1
		break
	fi
	echo "download attempt $attempt failed, retrying..."
	find dl -size -1024c -type f -delete 2>/dev/null || true
	attempt=$((attempt + 1))
done
if [ "$downloaded" -ne 1 ]; then
	make download -j1 V=s
fi

log "Building firmware"
if ! make -j"$JOBS" V=s 2>&1 | tee "$BUILD_LOG"; then
	cp -f .config "$OUT/.config" 2>/dev/null || true
	cp -f "$BUILD_LOG" "$OUT/build.log" 2>/dev/null || true
	fail "build failed"
fi

log "Checking image and exporting artifacts"
TARGET_DIR="$OPENWRT_DIR/bin/targets/ramips/mt76x8"
IMG="$(find "$TARGET_DIR" -name '*tplink_tl-wr841n-v13-squashfs-sysupgrade.bin' -print -quit)"
[ -n "$IMG" ] || fail "sysupgrade image not found in $TARGET_DIR"
SIZE="$(stat -c%s "$IMG")"
printf 'Image: %s\nSize: %s bytes (%s KiB)\nLimit: %s KiB; headroom: %s KiB\n' \
	"$IMG" "$SIZE" "$((SIZE / 1024))" "$((LIMIT / 1024))" "$(((LIMIT - SIZE) / 1024))"

if [ "$SIZE" -gt "$LIMIT" ]; then
	fail "image exceeds flash limit"
fi
if [ "$SIZE" -gt $((LIMIT - 512 * 1024)) ]; then
	printf 'WARNING: less than 512 KiB left for overlay\n'
fi

cp -f "$TARGET_DIR"/*tplink_tl-wr841n-v13*squashfs-sysupgrade.bin "$OUT"/
cp -f "$TARGET_DIR"/*tplink_tl-wr841n-v13*squashfs-tftp-recovery.bin "$OUT"/
cp -f "$TARGET_DIR"/sha256sums "$OUT"/
cp -f "$OPENWRT_DIR/.config" "$OUT/.config"
cp -f "$BUILD_LOG" "$OUT/build.log"
ls -lh "$OUT"
