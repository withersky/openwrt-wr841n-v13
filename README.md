# OpenWrt 25.12.7 для TP-Link TL-WR841N v13 (MT7628AN, 8/64 МБ, USB-мод)

Кастомный образ с включённым по DTS USB, минимальным LuCI, ZeroTier, FTP-шарой (`vsftpd`), Wi-Fi, switch и zram.

## Состав

- **USB**: `kmod-usb2` (тянет скрытый `kmod-usb-ehci` с `ehci-hcd`/`ehci-platform`; поддержка высокоскоростных USB 2.0 флешек), `kmod-usb-storage`, `kmod-usb-storage-uas`, `kmod-fs-exfat` + `kmod-fs-vfat` (флешка в exFAT или FAT32), `block-mount`. USB 1.1/OHCI (`kmod-usb-ohci`) и диагностические `usbutils`/`lsblk` намеренно исключены для экономии флеша.
- **Сеть**: `kmod-mt7603`, `wpad-basic-mbedtls` (поддерживает WPA2/WPA3 и режим Wi-Fi клиента для подключения к телефону), `iw`, `iwinfo`, `wireless-regdb`, `swconfig`
- **Веб**: `luci-base`, `luci-theme-openwrt` (лёгкая классическая тема вместо `luci-theme-bootstrap`), `luci-mod-network`, `luci-mod-status`, `luci-mod-system`, `luci-app-firewall`, `luci-proto-ppp`, `luci-proto-ipv6`, `rpcd-mod-rrdns`, `uhttpd` + `uhttpd-mod-ubus` (без TLS). `luci-light` не используется, т.к. тянет `luci-theme-bootstrap`.
- **Шара**: `vsftpd` (FTP; installed, disabled by default; configure via SSH)
- **VPN**: `zerotier` + `luci-app-zerotier` (Ser9ei v1.2.4: конфигурация сетей через UCI, статус, пиры, управление сервисом)
- **Память**: `kmod-zram`, `zram-swap` (по умолчанию 20 МиБ, `lzo-rle`); в `config.seed` принудительно включён `CONFIG_KERNEL_SWAP=y`, т.к. для `mt76x8` (`SMALL_FLASH`) своп по умолчанию выключен
- **Прочее**: `apk` (`apk-mbedtls`) в консоли, `luci-app-wol` + `etherwake` (Wake-on-LAN, меню Services → Wake on LAN)

## Файлы

- `patches/001-enable-usb.patch` — включает `&ehci` в `mt7628an_tplink_tl-wr841n-v13.dts` (`&ohci` остаётся выключенным).
- `patches/002-vsftpd-passive-ports.patch` — добавляет `pasv_min_port`/`pasv_max_port` в штатный init-скрипт `vsftpd` из feed `packages`.
- `config.seed` — сид `.config` для сборки.
- `.github/workflows/build.yml` — сборка образа в GitHub Actions.
- `build/` — простой одноразовый Docker-билдер (`build/README.md`).\n- package/luci-app-zerotier/` — вендоренная версия [Ser9ei/luci-app-zerotier](https://github.com/Ser9ei/luci-app-zerotier) v1.2.4 (меню Services → ZeroTier).
- `files/` — файловый оверлей прошивки: `uci-defaults`, которые убирают дефолтную сеть ZeroTier `earth` и задают параметры zram.
\n
## Как собрать

### Вариант 1: GitHub Actions

1. Запушить изменения в GitHub (или нажать **Run workflow** вручную на вкладке Actions; при ручном запуске можно указать тег OpenWrt, например `v25.12.8`).
2. Дождаться окончания job `Build OpenWrt for TL-WR841N v13` (40–70 минут).
3. Скачать артефакт `openwrt-<версия>-tplink_tl-wr841n-v13`:
   - `openwrt-25.12.7-ramips-mt76x8-tplink_tl-wr841n-v13-squashfs-sysupgrade.bin` — для прошивки через LuCI/SSH;
   - `...-squashfs-tftp-recovery.bin` — аварийное восстановление по TFTP;
   - `sha256sums` — контрольные суммы.
4. Проверить хеш и прошить sysupgrade-образ. При переходе с официального образа использовать `sysupgrade -n` (чистая конфигурация).

### Вариант 2: Локально в Docker

```sh
./build/build.sh
```

Скрипт собирает образ Ubuntu 24.04 с зависимостями, запускает одноразовый
контейнер (`docker run --rm`), внутри которого entrypoint клонирует OpenWrt,
применяет патчи, собирает прошивку и выгружает артефакты в `build/out/` на
хосте; после завершения контейнер удаляется. Подробности и ручной запуск —
в `build/README.md`.

Для сборки другой версии OpenWrt:

```sh
OPENWRT_VERSION=v25.12.8 ./build/build.sh
```

Если в новом релизе изменились исходники, к которым применяются патчи
`patches/001-enable-usb.patch` или `patches/002-vsftpd-passive-ports.patch`,
сборка остановится с ошибкой `patch does not apply cleanly`; патч нужно
будет обновить под новый код.

## После прошивки

```sh
dmesg | grep -i usb
cat /proc/partitions
block info
free -m
swapon -s
```

Настройка:

- **LuCI**: `http://192.168.1.1/` (uhttpd без HTTPS). В меню **Services** и **Services → ZeroTier** появятся свои страницы настройки.
- **zram**: по умолчанию 20 МиБ (`zram_size_mb=20`) и алгоритм `lzo-rle`; проверить `free -m`, `swapon -s` и `/etc/init.d/zram status` (в LuCI — **Status → Overview → Memory**, строка Swap). Размер и алгоритм меняются через UCI: `uci set system.@system[0].zram_size_mb=...; uci set system.@system[0].zram_comp_algo=lzo-rle; uci commit system; /etc/init.d/zram restart`.
- **FTP**: `vsftpd` установлен и выключен по умолчанию. Включить и настроить через SSH: `uci set vsftpd.global.disabled=0; uci set vsftpd.global.local_root=/mnt/usb; uci commit vsftpd; /etc/init.d/vsftpd enable; /etc/init.d/vsftpd start`\n- **ZeroTier**: дефолтная публичная сеть `earth` удаляется автоматически при первом запуске; введите свой Network ID на странице LuCI → join. В ZeroTier Central добавьте managed route `192.168.1.0/24 via <ZeroTier IP роутера>`, интерфейс `zt*` добавьте в firewall-зону с доступом к LAN и `input ACCEPT`.

## Если образ не влез

Лимит раздела — 7808 КиБ. Если сборка упадёт на проверке размера или останется меньше 512 КиБ под overlay, перенеси `zerotier` и `vsftpd` на extroot (USB-флешку) или откажись от лишних пакетов (например, `kmod-usb-storage-uas`, если флешка его не требует).

Поддерживаются exFAT (`kmod-fs-exfat`) и FAT32 (`kmod-fs-vfat`). Для ext4 добавь `CONFIG_PACKAGE_kmod-fs-ext4=y` (≈276 КБ), для NTFS — `CONFIG_PACKAGE_kmod-fs-ntfs3=y`.



