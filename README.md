# OpenWrt 25.12.7 для TP-Link TL-WR841N v13 (MT7628AN, 8/64 МБ, USB-мод)

Кастомный образ с включённым по DTS USB, минимальным LuCI, ZeroTier, FTP-шарой (`vsftpd`), Wi-Fi, switch и zram.

## Состав

- **USB**: `kmod-usb2` (тянет скрытый `kmod-usb-ehci` с `ehci-hcd`/`ehci-platform`), `kmod-usb-ohci`, `kmod-usb-storage`, `kmod-usb-storage-uas`, `kmod-fs-exfat` (флешка должна быть отформатирована в exFAT), `block-mount`, `usbutils`, `lsblk`
- **Сеть**: `kmod-mt7603`, `wpad-basic-mbedtls`, `iw`, `iwinfo`, `wireless-regdb`, `swconfig`
- **Веб**: `luci-light`, `luci-theme-bootstrap`, `luci-mod-network`, `luci-mod-status`, `luci-mod-system`, `luci-app-firewall`, `uhttpd` (без TLS)
- **Шара**: `vsftpd` (FTP; ksmbd/SMB намеренно исключён) + своя LuCI-страница `luci-app-vsftpd`
- **VPN**: `zerotier` + своя LuCI-страница `luci-app-zerotier`
- **Память**: `kmod-zram`, `zram-swap`

## Файлы

- `patches/001-enable-usb.patch` — включает `&ehci` и `&ohci` в `mt7628an_tplink_tl-wr841n-v13.dts`.
- `config.seed` — сид `.config` для сборки.
- `.github/workflows/build.yml` — сборка образа в GitHub Actions.
- `package/luci-app-vsftpd/` — своя LuCI-страница для настройки vsftpd (меню Services → FTP Server).
- `package/luci-app-zerotier/` — своя LuCI-страница для настройки ZeroTier (меню Services → ZeroTier).

## Как собрать

1. Запушить изменения в GitHub (или нажать **Run workflow** вручную на вкладке Actions).
2. Дождаться окончания job `Build OpenWrt for TL-WR841N v13` (40–70 минут).
3. Скачать артефакт `openwrt-25.12.7-tplink_tl-wr841n-v13`:
   - `openwrt-25.12.7-ramips-mt76x8-tplink_tl-wr841n-v13-squashfs-sysupgrade.bin` — для прошивки через LuCI/SSH;
   - `...-squashfs-tftp-recovery.bin` — аварийное восстановление по TFTP;
   - `sha256sums` — контрольные суммы.
4. Проверить хеш и прошить sysupgrade-образ. При переходе с официального образа использовать `sysupgrade -n` (чистая конфигурация).

## После прошивки

```sh
dmesg | grep -i -E 'ehci|ohci|usb'
lsusb
lsblk
free -m
swapon --show
```

Настройка:

- **LuCI**: `http://192.168.1.1/` (uhttpd без HTTPS). В меню **Services → FTP Server** и **Services → ZeroTier** появятся свои страницы настройки.
- **zram**: проверить `swapon --show`; при необходимости ужать размер zram до 16–32 МБ (по умолчанию пакет может занять половину RAM).
- **FTP**: отдельный пользователь (не root), `local_root=/mnt/usb`, `check_shell=NO`; пассивный режим — открыть порт 21 и диапазон passive-портов либо добавить `zt*` в зону `lan`.
- **ZeroTier**: введёте Network ID на странице LuCI → join; в ZeroTier Central добавить managed route `192.168.1.0/24 via <ZeroTier IP роутера>`; интерфейс `zt*` добавить в firewall-зону с доступом к LAN и `input ACCEPT`.

## Если образ не влез

Лимит раздела — 7808 КиБ. Если сборка упадёт на проверке размера или останется меньше 512 КиБ под overlay, убери из `config.seed` диагностические пакеты `usbutils` и `lsblk`, а в крайнем случае перенеси `zerotier` и `vsftpd` на extroot (USB-флешку).

Если флешка отформатирована не в exFAT, замени `CONFIG_PACKAGE_kmod-fs-exfat=y` на нужный модуль: `kmod-fs-vfat` (FAT32) или `kmod-fs-ext4` (ext4). Для NTFS — `kmod-fs-ntfs3`.
