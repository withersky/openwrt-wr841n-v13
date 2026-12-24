# OpenWrt 25.12.7 для TP-Link TL-WR841N v13 (MT7628AN, 8/64 МБ, USB-мод)

Кастомные образы для TL-WR841N v13: с поддержкой USB и без неё. Общая база —
минимальный LuCI, ZeroTier, Wi-Fi, switch, zram и Wake-on-LAN.

## Варианты

| Вариант | Что входит | Префикс образа |
| --- | --- | --- |
| `usb` | Всё из общего состава + USB 2.0 (EHCI) и USB 1.1 (OHCI), USB-накопители, exFAT/FAT32, `block-mount`, FTP-шара (`vsftpd`), сервер печати (`p910nd` + `luci-app-p910nd` + `kmod-usb-printer`) | `openwrt-<версия>-usb-...` |
| `no-usb` | Общий состав без USB-стека, ФС для флешек, `block-mount` и `vsftpd`; патч DTS с `&ehci` не применяется | `openwrt-<версия>-no-usb-...` |

## Состав

Общие пакеты (оба варианта):

- **Сеть**: `kmod-mt7603`, `wpad-basic-mbedtls` (поддерживает WPA2/WPA3 и режим Wi-Fi клиента для подключения к телефону), `iw`, `iwinfo`, `wireless-regdb`, `swconfig`
- **Веб**: `luci-base`, `luci-theme-openwrt` (лёгкая классическая тема вместо `luci-theme-bootstrap`), `luci-mod-network`, `luci-mod-status`, `luci-mod-system`, `luci-app-firewall`, `luci-proto-ppp`, `luci-proto-ipv6`, `rpcd-mod-rrdns`, `uhttpd` + `uhttpd-mod-ubus` (без TLS). `luci-light` не используется, т.к. тянет `luci-theme-bootstrap`.
- **VPN**: `zerotier` + `luci-app-zerotier` (Ser9ei v1.2.4: конфигурация сетей через UCI, статус, пиры, управление сервисом)
- **Память**: `kmod-zram`, `zram-swap` (по умолчанию 20 МиБ, `lzo-rle`); в `config.seed` принудительно включён `CONFIG_KERNEL_SWAP=y`, т.к. для `mt76x8` (`SMALL_FLASH`) своп по умолчанию выключен
- **Прочее**: `apk` (`apk-mbedtls`) в консоли, `luci-app-wol` + `etherwake` (Wake-on-LAN, меню Services → Wake on LAN)

Дополнительно в варианте `usb`:

- **USB**: `kmod-usb2` (тянет скрытый `kmod-usb-ehci` с `ehci-hcd`/`ehci-platform`; поддержка высокоскоростных USB 2.0 флешек), `kmod-usb-ohci` (USB 1.1/OHCI для старых устройств), `kmod-usb-storage`, `kmod-usb-storage-uas`, `kmod-fs-exfat` + `kmod-fs-vfat` (флешка в exFAT или FAT32), `block-mount`. Диагностические `usbutils`/`lsblk` намеренно исключены для экономии флеша.
- **Шара**: `vsftpd` (FTP; installed, disabled by default; configure via SSH)
- **Печать**: `p910nd` (RAW print-сервер на порту 9100), `luci-app-p910nd` (страница настройки в **LuCI → Services → p910nd**) и `kmod-usb-printer` (поддержка USB-принтеров). Пакеты входят в образ; подключите USB-принтер и включите сервис по SSH или в LuCI.

## Файлы

- `config.seed` — общая часть `.config` для обоих вариантов.
- `configs/usb.seed` — USB-пакеты, `vsftpd` и FTP-специфичные настройки для варианта `usb`.
- `configs/no-usb.seed` — фрагмент для варианта `no-usb` (дополнительные пакеты не включаются).
- `patches/001-enable-usb.patch` — включает `&ehci` в `mt7628an_tplink_tl-wr841n-v13.dts` (`&ohci` остаётся выключенным); применяется только для `usb`.
- `patches/002-vsftpd-passive-ports.patch` — добавляет `pasv_min_port`/`pasv_max_port` в штатный init-скрипт `vsftpd` из feed `packages`; применяется только для `usb`.
- `patches/003-openwrt-theme-custom-css.patch` — подключает `custom.css` в шапке темы `luci-theme-openwrt`; применяется для обоих вариантов.
- `.github/workflows/build.yml` — сборка обоих вариантов в GitHub Actions (matrix) и автоматическая публикация GitHub Release с тегом вида `vГГГГ.ММ.ДД-ЧЧММСС` (UTC) после каждой сборки.
- `build/` — простой одноразовый Docker-билдер (`build/README.md`).
- `package/luci-app-zerotier/` — вендоренная версия [Ser9ei/luci-app-zerotier](https://github.com/Ser9ei/luci-app-zerotier) v1.2.4 (меню Services → ZeroTier).
- `files/` — файловый оверлей прошивки: `uci-defaults`, которые убирают дефолтную сеть ZeroTier `earth`, создают закрытую firewall-зону `zerotier` с выключенными шаблонами правил и проброса порта, задают параметры zram и отключают `vsftpd` по умолчанию (последний файл попадает в образ только для `usb`), а также `www/luci-static/openwrt.org/custom.css` с серой палитрой темы.

## Тема LuCI

Стоковая синяя палитра `luci-theme-openwrt` заменена на нейтральную серую.
Все переопределения лежат в одном файле
`files/www/luci-static/openwrt.org/custom.css`: там заменены фон страницы,
акцентные кнопки и ссылки, индикаторы, прогресс-бары, всплывающие уведомления,
подсветка строк таблиц и выпадающих списков. Чтобы изменить оттенок серого,
достаточно поправить цвета в этом файле; патч
`patches/003-openwrt-theme-custom-css.patch` лишь добавляет подключение
`custom.css` после `cascade.css` в шапке темы.

## Как собрать

### Вариант 1: GitHub Actions

Сборка запускается автоматически при пуше изменений в GitHub. Сначала job
`Prepare build metadata` вычисляет единое время сборки в UTC (с секундами) и
тег релиза вида `v2026.12.24-101845`. Это время попадает в баннер,
`/etc/config/system` и в описание релиза, поэтому у обоих вариантов оно
одинаковое.

Затем параллельно собираются job'ы
`Build OpenWrt for TL-WR841N v13 (usb)` и
`Build OpenWrt for TL-WR841N v13 (no-usb)` (40–70 минут). В артефактах будут
лежать:

- `openwrt-v25.12.7-usb-tplink_tl-wr841n-v13` — полный образ с USB и FTP;
- `openwrt-v25.12.7-no-usb-tplink_tl-wr841n-v13` — облегчённый образ без USB и FTP.

В каждом артефакте:

- `openwrt-25.12.7-<вариант>-ramips-mt76x8-tplink_tl-wr841n-v13-squashfs-sysupgrade.bin` — для прошивки через LuCI/SSH;
- `...-squashfs-tftp-recovery.bin` — аварийное восстановление по TFTP;
- `sha256sums` — контрольные суммы.

#### Публикация GitHub Release

После успешной сборки обоих вариантов job **Publish GitHub Release**
автоматически создаёт GitHub Release с тегом и названием вида
`vГГГГ.ММ.ДД-ЧЧММСС` (UTC) от текущего коммита. В описании релиза указываются
время сборки и список коммитов, вошедших с предыдущего релиза, со ссылками на
них (для первого релиза — вся история коммитов). К релизу прикрепляются:

- оба `sysupgrade`-образа (`usb` и `no-usb`);
- оба `tftp-recovery`-образа;
- общий `sha256sums` для всех четырёх файлов.

Проверить хеш и прошить sysupgrade-образ. При переходе с официального образа
использовать `sysupgrade -n` (чистая конфигурация).

В баннере и `/etc/config/system` отображаются время сборки с секундами и
вариант (`usb` или `no-usb`).

### Вариант 2: Локально в Docker

```sh
./build/build.sh
```

По умолчанию скрипт собирает **оба** варианта последовательно в одном
одноразовом контейнере (`docker run --rm`), переиспользуя дерево сборки и
скомпилированный toolchain. Внутри entrypoint клонирует OpenWrt, применяет
нужные для варианта патчи, собирает прошивки и выгружает артефакты в
`build/out/usb/` и `build/out/no-usb/` на хосте; после завершения контейнер
удаляется. В каждой папке — `sysupgrade`-образ, `tftp-recovery`-образ,
`sha256sums`, `.config` и `build.log`. Подробности и ручной запуск — в
`build/README.md`.

Собрать только один вариант:

```sh
VARIANTS=usb ./build/build.sh
```

или

```sh
VARIANTS=no-usb ./build/build.sh
```

Для сборки другой версии OpenWrt:

```sh
OPENWRT_VERSION=v25.12.8 ./build/build.sh
```

Если в новом релизе изменились исходники, к которым применяются патчи
`patches/001-enable-usb.patch` или `patches/002-vsftpd-passive-ports.patch`,
сборка `usb` остановится с ошибкой `patch does not apply cleanly`; патч нужно
будет обновить под новый код. Вариант `no-usb` эти патчи не применяет.

## После прошивки

Для варианта `usb`:

```sh
dmesg | grep -i usb
cat /proc/partitions
block info
free -m
swapon -s
```

- **Печать**: подключите USB-принтер, убедитесь, что устройство появилось (`dmesg | grep -i usb`, `ls /dev/usb/lp0`), затем включите сервис:
  ```sh
  uci set p910nd.@p910nd[0].enabled='1'
  uci commit p910nd
  /etc/init.d/p910nd enable
  /etc/init.d/p910nd start
  ```
  Настройте в **LuCI → Services → p910nd** (по умолчанию порт `9100`, устройство `/dev/usb/lp0`). В Windows добавьте сетевой принтер по IP роутера, порт `9100`, протокол RAW (Raw TCP).

Для обоих вариантов достаточно проверить память:

```sh
free -m
swapon -s
```

Настройка:

- **LuCI**: `http://192.168.1.1/` (uhttpd без HTTPS). В меню **Services** и **Services → ZeroTier** появятся свои страницы настройки.
- **zram**: по умолчанию 20 МиБ (`zram_size_mb=20`) и алгоритм `lzo-rle`; проверить `free -m`, `swapon -s` и `/etc/init.d/zram status` (в LuCI — **Status → Overview → Memory**, строка Swap). Размер и алгоритм меняются через UCI: `uci set system.@system[0].zram_size_mb=...; uci set system.@system[0].zram_comp_algo=lzo-rle; uci commit system; /etc/init.d/zram restart`.
- **FTP** (только `usb`): `vsftpd` установлен и выключен по умолчанию. Включить и настроить через SSH: `uci set vsftpd.global.disabled=0; uci set vsftpd.global.local_root=/mnt/usb; uci commit vsftpd; /etc/init.d/vsftpd enable; /etc/init.d/vsftpd start`.
- **ZeroTier**: дефолтная публичная сеть `earth` удаляется автоматически при первом запуске; введите свой Network ID на странице LuCI → join. Firewall-зона `zerotier` создаётся автоматически (`42_zerotier-firewall`):
  - зона `zerotier` покрывает все интерфейсы `zt+` (wildcard `fw4`, hotplug не нужен), `input = REJECT`, `forward = REJECT`, `output = ACCEPT`, `masq = 1`, `mtu_fix = 1` — по умолчанию доступ к роутеру и LAN через ZeroTier закрыт;
  - в **Network → Firewall → Traffic Rules** добавлены выключенные шаблоны `ZeroTier to Router SSH` (TCP 22) и `ZeroTier to Router LuCI` (TCP 80): включи нужный, чтобы открыть конкретный порт роутера через его ZeroTier IP;
  - в **Network → Firewall → Port Forwards** добавлен выключенный шаблон `ZeroTier LAN forward example` (порт `8080` tcp/udp на стороне ZeroTier → `192.168.1.100:80` в LAN): открой его, выбери внутренний IP/порты и включи.

  Для доступа ко всей LAN без проброса отдельных портов добавь в **Network → Firewall → Zones** forwarding `zerotier → lan`, а в ZeroTier Central — managed route `192.168.1.0/24 via <ZeroTier IP роутера>` и включи managed routes на клиентах. Обратный доступ (LAN → ZeroTier) включается forwarding-правилом `lan → zerotier`. Если роутер должен работать exit node (интернет для ZeroTier-клиентов), дополнительно создай forwarding `zerotier → wan`.

## Если образ не влез

Лимит раздела — 7808 КиБ. Если сборка упадёт на проверке размера или останется меньше 512 КиБ под overlay, попробуй вариант `no-usb` (он заметно легче) или перенеси `zerotier`/`vsftpd` на extroot (USB-флешку). Для `usb` можно отказаться от лишних пакетов (например, `kmod-usb-storage-uas`, если флешка его не требует).

Поддерживаются exFAT (`kmod-fs-exfat`) и FAT32 (`kmod-fs-vfat`). Для ext4 добавь `CONFIG_PACKAGE_kmod-fs-ext4=y` (≈276 КБ), для NTFS — `CONFIG_PACKAGE_kmod-fs-ntfs3=y` в `configs/usb.seed`.
