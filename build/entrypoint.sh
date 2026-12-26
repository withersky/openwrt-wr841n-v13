#!/bin/bash
set -euo pipefail

SRC="${SRC:-/src}"
OUT="${OUT:-/out}"
BUILD_ROOT="${BUILD_ROOT:-/build}"
OPENWRT_VERSION="${OPENWRT_VERSION:-v25.12.7}"
VARIANTS="${VARIANTS:-usb no-usb}"
LIMIT=$((7808 * 1024))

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

	status=0
	setpriv --reuid="$builder_uid" --regid="$builder_gid" --clear-groups \
		env HOME=/home/builder \
			SRC="$SRC" \
			OUT="$BUILD_ROOT/out" \
			BUILD_ROOT="$BUILD_ROOT" \
			OPENWRT_VERSION="$OPENWRT_VERSION" \
			VARIANTS="$VARIANTS" \
			JOBS="${JOBS:-}" \
			BUILD_DATETIME="${BUILD_DATETIME:-}" \
			/entrypoint.sh build || status=$?

	cp -af "$BUILD_ROOT/out/." "$OUT/" 2>/dev/null || true
	chown -R "$uid:$gid" "$OUT" 2>/dev/null || true

	if [ "$status" -ne 0 ]; then
		printf 'ERROR: build failed (exit %s); logs in %s\n' "$status" "$OUT" >&2
		exit "$status"
	fi

	log "Artifacts copied to $OUT"
	exit 0
fi

JOBS="${JOBS:-$(nproc)}"
OPENWRT_DIR="$BUILD_ROOT/openwrt"
mkdir -p "$OUT"

for variant in $VARIANTS; do
	case "$variant" in
		usb|no-usb) ;;
		*) fail "unknown variant '$variant' in VARIANTS (allowed: usb no-usb)" ;;
	esac
done

# Build no-usb first when both are requested: it avoids rebuilding after
# removing packages and lets the second build reuse the compiled toolchain.
SELECTED_VARIANTS=""
for variant in no-usb usb; do
	case " $VARIANTS " in
		*" $variant "*) SELECTED_VARIANTS="${SELECTED_VARIANTS:+$SELECTED_VARIANTS }$variant" ;;
	esac
done
[ -n "$SELECTED_VARIANTS" ] || fail "VARIANTS is empty (allowed: usb no-usb)"

log "OpenWrt $OPENWRT_VERSION (jobs: $JOBS; variants: $SELECTED_VARIANTS)"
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

log "Updating feeds"
cd "$OPENWRT_DIR"
./scripts/feeds update packages luci

log "Installing required feed packages"
./scripts/feeds install \
	luci-base luci-app-package-manager luci-theme-openwrt luci-mod-network luci-mod-status \
	luci-mod-system luci-app-firewall luci-proto-ppp luci-proto-ipv6 \
	rpcd-mod-rrdns luci-app-wol \
	vsftpd zerotier etherwake \
	p910nd luci-app-p910nd

log "Applying OpenWrt theme custom CSS patch"
apply_patch "$OPENWRT_DIR/feeds/luci" "$SRC/patches/003-openwrt-theme-custom-css.patch"

case " $SELECTED_VARIANTS " in
	*" usb "*)
		log "Applying vsftpd passive-ports patch"
		apply_patch "$OPENWRT_DIR/feeds/packages" "$SRC/patches/002-vsftpd-passive-ports.patch"
		;;
esac

log "Copying custom LuCI packages"
rm -rf "$OPENWRT_DIR/package/luci-app-zerotier"
cp -r "$SRC/package/luci-app-zerotier" "$OPENWRT_DIR/package/"

OPENWRT_FULL_VERSION="${OPENWRT_VERSION}"
if [ -f "$OPENWRT_DIR/include/version.mk" ]; then
	VERNUM="$(grep '^VERSION_NUMBER:=' "$OPENWRT_DIR/include/version.mk" | tail -1 | sed -n 's/.*,\([^)]*\))/\1/p' | xargs || true)"
	VERCODE="$(grep '^VERSION_CODE:=' "$OPENWRT_DIR/include/version.mk" | tail -1 | sed -n 's/.*,\([^)]*\))/\1/p' | xargs || true)"
	if [ -n "$VERNUM" ]; then
		OPENWRT_FULL_VERSION="$VERNUM"
		[ -n "$VERCODE" ] && OPENWRT_FULL_VERSION="$OPENWRT_FULL_VERSION, $VERCODE"
	fi
fi
log "OpenWrt full version: $OPENWRT_FULL_VERSION"

usb_patch_applied=0

ensure_usb_patch() {
	if [ "$1" = "usb" ]; then
		if [ "$usb_patch_applied" -eq 0 ]; then
			log "Applying USB DTS patch"
			apply_patch "$OPENWRT_DIR" "$SRC/patches/001-enable-usb.patch"
			usb_patch_applied=1
		fi
	elif [ "$usb_patch_applied" -eq 1 ]; then
		git -C "$OPENWRT_DIR" apply -R "$SRC/patches/001-enable-usb.patch"
		usb_patch_applied=0
		log "Reverted USB DTS patch"
	fi
}

if [ -z "${BUILD_DATETIME:-}" ]; then
	BUILD_DATETIME="$(date -u +'%Y-%m-%d %H:%M:%S UTC')"
fi

for variant in $SELECTED_VARIANTS; do
	log "=== Variant: $variant ==="
	ensure_usb_patch "$variant"

	log "Copying firmware files overlay ($variant)"
	rm -rf "$OPENWRT_DIR/files"
	cp -r "$SRC/files" "$OPENWRT_DIR/"
	if [ "$variant" = "no-usb" ]; then
		rm -f "$OPENWRT_DIR/files/etc/uci-defaults/95_vsftpd-disable"
	fi

	log "Setting build date and variant in banner"
	sed -i \
		-e "s/{{BUILD_DATETIME}}/${BUILD_DATETIME}/g" \
		-e "s/{{OPENWRT_FULL_VERSION}}/${OPENWRT_FULL_VERSION}/g" \
		-e "s/{{VARIANT}}/${variant}/g" \
		"$OPENWRT_DIR/files/etc/banner" "$OPENWRT_DIR/files/etc/config/system"

	log "Configuring ($variant)"
	cat "$SRC/config.seed" "$SRC/configs/${variant}.seed" > "$OPENWRT_DIR/.config"
	cd "$OPENWRT_DIR"
	make defconfig

	grep -q '^CONFIG_TARGET_ramips_mt76x8_DEVICE_tplink_tl-wr841n-v13=y' .config \
		|| fail "target device was not selected ($variant)"
	if grep -q '^CONFIG_PACKAGE_kmod-fs-ksmbd=y' .config || grep -q '^CONFIG_PACKAGE_ksmbd-server=y' .config; then
		fail "ksmbd must not be included ($variant)"
	fi
	if grep -q '^CONFIG_PACKAGE_luci-theme-bootstrap=y' .config; then
		fail "luci-theme-bootstrap must not be included ($variant)"
	fi
	grep -q '^CONFIG_PACKAGE_luci-base=y' .config || fail "luci-base was not selected ($variant)"
	grep -q '^CONFIG_KERNEL_SWAP=y' .config || fail "CONFIG_KERNEL_SWAP was not enabled (needed for zram on SMALL_FLASH target) ($variant)"
	grep -q '^CONFIG_KERNEL_ZRAM_DEF_COMP_LZORLE=y' .config || fail "lzo-rle zram compressor was not selected ($variant)"

	for sym in \
		CONFIG_PACKAGE_apk-mbedtls \
		CONFIG_PACKAGE_luci-app-package-manager \
		CONFIG_PACKAGE_zerotier \
		CONFIG_PACKAGE_zram-swap \
		CONFIG_PACKAGE_luci-theme-openwrt \
		CONFIG_PACKAGE_uhttpd-mod-ubus \
		CONFIG_PACKAGE_luci-app-wol \
		CONFIG_PACKAGE_etherwake \
		CONFIG_PACKAGE_luci-app-zerotier; do
		grep -q "^${sym}=y" .config || fail "$sym was not selected ($variant)"
	done

	if [ "$variant" = "usb" ]; then
		for sym in \
			CONFIG_PACKAGE_vsftpd \
			CONFIG_PACKAGE_kmod-usb2 \
			CONFIG_PACKAGE_kmod-usb-ohci \
			CONFIG_PACKAGE_kmod-usb-storage \
			CONFIG_PACKAGE_kmod-usb-storage-uas \
			CONFIG_PACKAGE_kmod-fs-exfat \
			CONFIG_PACKAGE_kmod-fs-vfat \
			CONFIG_PACKAGE_block-mount \
			CONFIG_PACKAGE_kmod-usb-printer \
			CONFIG_PACKAGE_p910nd \
			CONFIG_PACKAGE_luci-app-p910nd; do
			grep -q "^${sym}=y" .config || fail "$sym was not selected ($variant)"
		done
	else
		if grep -Eq '^CONFIG_PACKAGE_(kmod-usb[^=]*|kmod-fs-exfat|kmod-fs-vfat|block-mount|vsftpd|p910nd|luci-app-p910nd)=y' .config; then
			fail "no-usb variant must not select USB/FTP/printing packages"
		fi
	fi

	log "Downloading sources ($variant)"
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

	log "Building firmware ($variant)"
	BUILD_LOG="$BUILD_ROOT/build-${variant}.log"
	export EXTRA_IMAGE_NAME="$variant"
	if ! make -j"$JOBS" V=s EXTRA_IMAGE_NAME="$variant" 2>&1 | tee "$BUILD_LOG"; then
		VARIANT_OUT="$OUT/$variant"
		mkdir -p "$VARIANT_OUT"
		cp -f .config "$VARIANT_OUT/.config" 2>/dev/null || true
		cp -f "$BUILD_LOG" "$VARIANT_OUT/build.log" 2>/dev/null || true
		fail "build failed ($variant)"
	fi

	log "Checking image and exporting artifacts ($variant)"
	TARGET_DIR="$OPENWRT_DIR/bin/targets/ramips/mt76x8"
	IMG="$(find "$TARGET_DIR" -name "*-${variant}-ramips-mt76x8-tplink_tl-wr841n-v13-squashfs-sysupgrade.bin" -print -quit)"
	[ -n "$IMG" ] || fail "sysupgrade image not found in $TARGET_DIR ($variant)"
	SIZE="$(stat -c%s "$IMG")"
	printf 'Variant: %s\nImage: %s\nSize: %s bytes (%s KiB)\nLimit: %s KiB; headroom: %s KiB\n' \
		"$variant" "$IMG" "$SIZE" "$((SIZE / 1024))" "$((LIMIT / 1024))" "$(((LIMIT - SIZE) / 1024))"

	if [ "$SIZE" -gt "$LIMIT" ]; then
		fail "image exceeds flash limit ($variant)"
	fi
	if [ "$SIZE" -gt $((LIMIT - 512 * 1024)) ]; then
		printf 'WARNING: less than 512 KiB left for overlay (%s)\n' "$variant"
	fi

	VARIANT_OUT="$OUT/$variant"
	mkdir -p "$VARIANT_OUT"
	cp -f "$TARGET_DIR"/*"-${variant}-ramips-mt76x8-tplink_tl-wr841n-v13"-*squashfs-sysupgrade.bin "$VARIANT_OUT"/
	cp -f "$TARGET_DIR"/*"-${variant}-ramips-mt76x8-tplink_tl-wr841n-v13"-*squashfs-tftp-recovery.bin "$VARIANT_OUT"/
	(
		cd "$VARIANT_OUT"
		sha256sum -- *.bin > sha256sums
	)
	cp -f "$OPENWRT_DIR/.config" "$VARIANT_OUT/.config"
	cp -f "$BUILD_LOG" "$VARIANT_OUT/build.log"
	ls -lh "$VARIANT_OUT"
done

log "All requested variants built"
