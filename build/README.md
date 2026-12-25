# Простой Docker-билдер

Сборка идёт полностью внутри одноразового контейнера на базе Ubuntu 24.04:
entrypoint клонирует и собирает OpenWrt, копирует готовые файлы в
`build/out/` на хосте, после чего контейнер удаляется (`docker run --rm`).
Дерево сборочных файлов остаётся только слоем контейнера и исчезает вместе с ним.

## Требования

- Docker;
- ~15–20 ГБ свободного места в хранилище Docker на время сборки;
- интернет для загрузки OpenWrt, фидов и исходников пакетов.

## Запуск

Из корня репозитория:

```sh
./build/build.sh
```

По умолчанию собираются оба варианта — `usb` и `no-usb` — последовательно в
одном контейнере и одном дереве OpenWrt (toolchain и общие пакеты
переиспользуются). Ход сборки выводится в консоль. Готовые файлы появятся в
`build/out/`:

- `build/out/usb/` — полный образ с USB, печатью (`p910nd` + `luci-app-p910nd`) и `vsftpd`;
- `build/out/no-usb/` — облегчённый образ без USB-стека, ФС для флешек,
  `block-mount`, печати и `vsftpd`.

В каждой папке:

- `*tplink_tl-wr841n-v13*squashfs-sysupgrade.bin`
- `*tplink_tl-wr841n-v13*squashfs-tftp-recovery.bin`
- `sha256sums`
- `build.log`
- `.config`

Имена файлов содержат вариант: `openwrt-<версия>-usb-...` и
`openwrt-<версия>-no-usb-...`.

## Параметры

- `OPENWRT_VERSION=v25.12.7` — тег OpenWrt в репозитории `openwrt/openwrt`.
- `VARIANTS="usb no-usb"` — какие варианты собирать (можно указать один:
  `VARIANTS=usb` или `VARIANTS=no-usb`).
- `JOBS=4` — число параллельных job'ов `make` (по умолчанию `nproc`).
- `BUILD_DATETIME="2026-12-24 12:00:00 UTC"` — время сборки для баннера и
  `/etc/config/system` (по умолчанию текущее время UTC).
- `IMAGE=openwrt-wr841n-builder:local` — имя локального Docker-образа билдера.

Примеры:

```sh
JOBS=4 OPENWRT_VERSION=v25.12.7 ./build/build.sh
VARIANTS=no-usb ./build/build.sh
VARIANTS=usb OPENWRT_VERSION=v25.12.8 ./build/build.sh
```

## Сборка новой версии OpenWrt

Когда выйдет новый релиз, просто укажи его тег:

```sh
OPENWRT_VERSION=v25.12.8 ./build/build.sh
```

Скрипт клонирует указанный тег, заново применит патчи и соберёт образы.
Патчи `patches/001-enable-usb.patch` и `patches/002-vsftpd-passive-ports.patch`
применяются только для варианта `usb`, а
`patches/003-openwrt-theme-custom-css.patch` — для обоих вариантов. Если патч
перестанет применяться из-за изменений в новом OpenWrt, сборка остановится с
сообщением `patch does not apply cleanly` — тогда нужно обновить
соответствующий файл в `patches/` под новый исходник.

## Ручной запуск

```sh
mkdir -p build/out
docker build -t openwrt-wr841n-builder:local -f build/Dockerfile build
docker run --rm -it \
  -e "LOCAL_UID=$(id -u)" \
  -e "LOCAL_GID=$(id -g)" \
  -e "OPENWRT_VERSION=v25.12.7" \
  -e "VARIANTS=usb no-usb" \
  -v "$PWD:/src:ro" \
  -v "$PWD/build/out:/out" \
  openwrt-wr841n-builder:local
```

## Файлы

- `Dockerfile` — Ubuntu 24.04 с зависимостями сборки OpenWrt.
- `entrypoint.sh` — клонирование, патчи, сборка выбранных вариантов, проверка
  размера и выгрузка артефактов в `/out/<вариант>/`; сама сборка выполняется не
  от root.
- `build.sh` — сборка образа и запуск одноразового контейнера.
