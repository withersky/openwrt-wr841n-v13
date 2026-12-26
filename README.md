# OpenWrt 25.12.7 для TP-Link TL-WR841N v13 (MT7628AN, 8/64 МБ, USB-мод)

Кастомные образы для TL-WR841N v13: с поддержкой USB и без неё. Общая база —
минимальный LuCI, ZeroTier, Wi-Fi, switch, zram и Wake-on-LAN (`etherwake` в CLI
и `luci-app-wol` в LuCI).

## Варианты

| Вариант | Что входит | Префикс образа |
| --- | --- | --- |
| `usb` | Всё из общего состава + USB 2.0 (EHCI) и USB 1.1 (OHCI), USB-накопители, exFAT/FAT32, `block-mount`, FTP-шара (`vsftpd`), печать по USB (`p910nd` + `luci-app-p910nd`) | `openwrt-<версия>-usb-...` |
| `no-usb` | Общий состав без USB-стека, ФС для флешек, `block-mount`, `vsftpd` и печати; USB DTS-патч (`&ehci`/`&ohci`) не применяется | `openwrt-<версия>-no-usb-...` |

## Состав

Общие пакеты (оба варианта):

- **Сеть**: `kmod-mt7603`, `wpad-basic-mbedtls` (поддерживает WPA2/WPA3 и режим Wi-Fi клиента для подключения к телефону), `iw`, `iwinfo`, `wireless-regdb`, `swconfig`
- **Веб**: `luci-base`, `luci-app-package-manager` (страница **System → Software** и `/usr/libexec/package-manager-call`, который использует `luci-app-p910nd`), `luci-theme-openwrt` (лёгкая классическая тема вместо `luci-theme-bootstrap`), `luci-mod-network`, `luci-mod-status`, `luci-mod-system`, `luci-app-firewall`, `luci-proto-ppp`, `luci-proto-ipv6`, `rpcd-mod-rrdns`, `uhttpd` + `uhttpd-mod-ubus` (без TLS). `luci-light` не используется, т.к. тянет `luci-theme-bootstrap`.
- **VPN**: `zerotier` + `luci-app-zerotier` (Ser9ei v1.2.4: конфигурация сетей через UCI, статус, пиры, управление сервисом)
- **Память**: `kmod-zram`, `zram-swap` (по умолчанию 20 МиБ, `lzo-rle`); в `config.seed` принудительно включён `CONFIG_KERNEL_SWAP=y`, т.к. для `mt76x8` (`SMALL_FLASH`) своп по умолчанию выключен
- **Прочее**: `apk` (`apk-mbedtls`) в консоли, `etherwake` + `luci-app-wol` (Wake-on-LAN: CLI/SSH и LuCI → **Services → Wake on LAN**)

Дополнительно в варианте `usb`:

- **USB**: `kmod-usb2` (тянет скрытый `kmod-usb-ehci` с `ehci-hcd`/`ehci-platform`; поддержка высокоскоростных USB 2.0 флешек), `kmod-usb-ohci` (USB 1.1/OHCI для старых устройств), `kmod-usb-storage`, `kmod-usb-storage-uas`, `kmod-fs-exfat` + `kmod-fs-vfat` (флешка в exFAT или FAT32), `block-mount`. Диагностические `usbutils`/`lsblk` намеренно исключены для экономии флеша.
- **Шара**: `vsftpd` (FTP; установлен, выключен по умолчанию через `95_vsftpd-disable`; настройка через SSH)
- **Печать**: `kmod-usb-printer` (`usblp`), `p910nd` и `luci-app-p910nd` (print-сервер на TCP 9100+port, страница LuCI **Services → p910nd**). В `/etc/config/p910nd` по умолчанию `enabled 0`, устройство `/dev/usb/lp0`; hotplug `20-p910nd` выставляет права на `/dev/usb/lpX` и перезапускает сервис при подключении принтера

## Файлы

- `config.seed` — общая часть `.config` для обоих вариантов.
- `configs/usb.seed` — USB-пакеты, печать (`p910nd`, `luci-app-p910nd`, `kmod-usb-printer`) и `vsftpd` для варианта `usb`.
- `configs/no-usb.seed` — фрагмент для варианта `no-usb` (дополнительные пакеты не включаются).
- `patches/001-enable-usb.patch` — включает `&ehci` (USB 2.0) и `&ohci` (USB 1.1) в `mt7628an_tplink_tl-wr841n-v13.dts`; применяется только для `usb`.
- `patches/002-vsftpd-passive-ports.patch` — добавляет `pasv_min_port`/`pasv_max_port` в штатный init-скрипт `vsftpd` из feed `packages`; применяется только для `usb`.
- `patches/003-openwrt-theme-custom-css.patch` — подключает `custom.css` в шапке темы `luci-theme-openwrt`; применяется для обоих вариантов.
- `.github/workflows/build.yml` — сборка обоих вариантов в GitHub Actions (matrix) и автоматическая публикация GitHub Release с тегом вида `vГГГГ.ММ.ДД-ЧЧММСС` (UTC) после каждой сборки.
- `build/` — простой одноразовый Docker-билдер (`build/README.md`).
- `package/luci-app-zerotier/` — вендоренная версия [Ser9ei/luci-app-zerotier](https://github.com/Ser9ei/luci-app-zerotier) v1.2.4 (меню Services → ZeroTier).
- `files/etc/banner`, `files/etc/config/system` — баннер (версия OpenWrt, вариант, время сборки) и системный конфиг NTP/hostname.
- `files/etc/uci-defaults/20_zram-defaults` — zram 20 МиБ, алгоритм `lzo-rle`.
- `files/etc/uci-defaults/30_leds` — добавляет стандартные LED-секции для TL-WR841N v13 (`wlan2g`, `lan1..lan4`, `wan`): статический `files/etc/config/system` не даёт `config_generate` создать их автоматически.
- `files/etc/uci-defaults/41_zerotier-no-earth` — удаляет дефолтную публичную сеть ZeroTier `earth`.
- `files/etc/uci-defaults/42_zerotier-firewall` — создаёт закрытую firewall-зону `zerotier` с выключенными шаблонами правил и проброса порта.
- `files/etc/uci-defaults/95_vsftpd-disable` — отключает `vsftpd` по умолчанию; в образ `no-usb` этот файл не попадает.
- `files/www/luci-static/openwrt.org/custom.css` — серая палитра темы.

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

Сборка запускается автоматически при пуше изменений в GitHub или вручную
(`workflow_dispatch`). Сначала job
`Prepare build metadata` вычисляет единое время сборки в UTC (с секундами) и
тег релиза вида `v2026.12.24-101845`. Это время попадает в баннер,
`/etc/config/system` и в описание релиза, поэтому у обоих вариантов оно
одинаковое.

Затем параллельно собираются job'ы
`Build OpenWrt for TL-WR841N v13 (usb)` и
`Build OpenWrt for TL-WR841N v13 (no-usb)` (40–70 минут). Каждый вариант
собирается в Docker через `./build/build.sh` — той же логикой, что и при
локальной сборке. В артефактах будут лежать:

- `openwrt-v25.12.7-usb-tplink_tl-wr841n-v13` — полный образ с USB, печатью и FTP;
- `openwrt-v25.12.7-no-usb-tplink_tl-wr841n-v13` — облегчённый образ без USB, печати и FTP.

В каждом артефакте:

- `openwrt-25.12.7-<вариант>-ramips-mt76x8-tplink_tl-wr841n-v13-squashfs-sysupgrade.bin` — для прошивки через LuCI/SSH;
- `...-squashfs-tftp-recovery.bin` — аварийное восстановление по TFTP;
- `sha256sums` — контрольные суммы;
- `.config`, `build.log` — конфигурация и полный лог сборки варианта.

Если сборка упала, `build.log` и `.config` выгружаются отдельным артефактом
`build-log-<вариант>`.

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

В баннере отображаются версия OpenWrt, вариант (`usb` или `no-usb`) и время
сборки с секундами; в `/etc/config/system` — время сборки.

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
`patches/001-enable-usb.patch`, `patches/002-vsftpd-passive-ports.patch` или
`patches/003-openwrt-theme-custom-css.patch`, сборка остановится с ошибкой
`patch does not apply cleanly`; патч нужно будет обновить под новый код.
Вариант `no-usb` не применяет патчи `001` и `002`, но применяет `003`.

## После прошивки

Для варианта `usb`:

```sh
dmesg | grep -i usb
cat /proc/partitions
block info
free -m
swapon -s
```

Для обоих вариантов достаточно проверить память:

```sh
free -m
swapon -s
```

Настройка:

- **LuCI**: `http://192.168.1.1/` (uhttpd без HTTPS). В меню **Services** появятся страницы **ZeroTier**, **Wake on LAN** (в обоих вариантах) и **p910nd - Printer server** (только `usb`).
- **zram**: по умолчанию 20 МиБ (`zram_size_mb=20`) и алгоритм `lzo-rle`; проверить `free -m`, `swapon -s` и `/etc/init.d/zram status` (в LuCI — **Status → Overview → Memory**, строка Swap). Размер и алгоритм меняются через UCI: `uci set system.@system[0].zram_size_mb=...; uci set system.@system[0].zram_comp_algo=lzo-rle; uci commit system; /etc/init.d/zram restart`.
- **Wake-on-LAN**: `etherwake` доступен из SSH/консоли (`etherwake -i br-lan <MAC>`), в LuCI — страница **Services → Wake on LAN** (`luci-app-wol`, конфиг `/etc/config/luci-wol`).
- **Печать** (только `usb`): подключи USB-принтер, затем включи сервис в **Services → p910nd** или через SSH: `uci set p910nd.@p910nd[0].enabled='1'; uci commit p910nd; /etc/init.d/p910nd restart`. При необходимости поменяй `device` (`/dev/usb/lp0`), `port` (`0` → TCP 9100) и `bidirectional`. Hotplug-скрипт автоматически выставляет права на устройство и перезапускает `p910nd` при подключении принтера.
- **FTP** (только `usb`): `vsftpd` установлен и выключен по умолчанию (`95_vsftpd-disable`). Штатно используется `/etc/vsftpd.conf` (параметр UCI `vsftpd.global.conf_file`). Отредактируй его (например, `local_root=/mnt/usb`), затем по SSH включи сервис: `uci set vsftpd.global.disabled='0'; uci commit vsftpd; /etc/init.d/vsftpd enable; /etc/init.d/vsftpd restart`. Если хочешь задавать параметры через UCI, удали `vsftpd.global.conf_file` (`uci -q delete vsftpd.global.conf_file`): тогда init сгенерирует конфиг из UCI-опций (`vsftpd.global.local_root`, а также `pasv_min_port`/`pasv_max_port`, поддержанные патчем `002-vsftpd-passive-ports.patch`).
- **ZeroTier**: дефолтная публичная сеть `earth` удаляется автоматически при первом запуске; введите свой Network ID на странице LuCI → join. Firewall-зона `zerotier` создаётся автоматически (`42_zerotier-firewall`):
  - зона `zerotier` покрывает все интерфейсы `zt+` (wildcard `fw4`, hotplug не нужен), `input = REJECT`, `forward = REJECT`, `output = ACCEPT`, `masq = 1`, `mtu_fix = 1` — по умолчанию доступ к роутеру и LAN через ZeroTier закрыт;
  - в **Network → Firewall → Traffic Rules** добавлены выключенные шаблоны `ZeroTier to Router SSH` (TCP 22) и `ZeroTier to Router LuCI` (TCP 80): включи нужный, чтобы открыть конкретный порт роутера через его ZeroTier IP;
  - в **Network → Firewall → Port Forwards** добавлен выключенный шаблон `ZeroTier LAN forward example (edit, then enable)` (порт `8080` tcp/udp на стороне ZeroTier → `192.168.1.100:80` в LAN): открой его, выбери внутренний IP/порты и включи.

  Для доступа ко всей LAN без проброса отдельных портов добавь в **Network → Firewall → Zones** forwarding `zerotier → lan`, а в ZeroTier Central — managed route `192.168.1.0/24 via <ZeroTier IP роутера>` и включи managed routes на клиентах. Обратный доступ (LAN → ZeroTier) включается forwarding-правилом `lan → zerotier`. Если роутер должен работать exit node (интернет для ZeroTier-клиентов), дополнительно создай forwarding `zerotier → wan`.

## Если образ не влез

Лимит раздела — 7808 КиБ. Сборка упадёт, если образ превысит этот лимит, и предупредит, если под overlay останется меньше 512 КиБ. В текущей сборке `usb` из-за печати squashfs перешагивает 64-КиБ границу: sysupgrade-образ занимает ~6848 КиБ, а overlay — 960 КиБ; в `no-usb` overlay — 1280 КиБ. Если понадобится место, попробуй вариант `no-usb` (он заметно легче) или перенеси `zerotier`/`vsftpd` на extroot (USB-флешку). Для `usb` можно отказаться от лишних пакетов (например, `kmod-usb-storage-uas`, если флешка его не требует).

Поддерживаются exFAT (`kmod-fs-exfat`) и FAT32 (`kmod-fs-vfat`). Для ext4 добавь `CONFIG_PACKAGE_kmod-fs-ext4=y` (≈276 КБ), для NTFS — `CONFIG_PACKAGE_kmod-fs-ntfs3=y` в `configs/usb.seed`.
