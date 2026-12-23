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

Скрипт соберёт образ `openwrt-wr841n-builder:local` и запустит контейнер с
`--rm`. Ход сборки выводится в консоль и сохраняется в `build/out/build.log`.
Готовые файлы появятся в `build/out/`:

- `*tplink_tl-wr841n-v13*squashfs-sysupgrade.bin`
- `*tplink_tl-wr841n-v13*squashfs-tftp-recovery.bin`
- `sha256sums`
- `build.log`
- `.config`

## Параметры

- `OPENWRT_VERSION=v25.12.7` — тег OpenWrt в репозитории `openwrt/openwrt`.
- `JOBS=4` — число параллельных job'ов `make` (по умолчанию `nproc`).

Пример:

```sh
JOBS=4 OPENWRT_VERSION=v25.12.7 ./build/build.sh
```

## Сборка новой версии OpenWrt

Когда выйдет новый релиз, просто укажи его тег:

```sh
OPENWRT_VERSION=v25.12.8 ./build/build.sh
```

Скрипт клонирует указанный тег, заново применит патчи и соберёт образ.
Если патч перестанет применяться из-за изменений в новом OpenWrt, сборка
остановится с сообщением `patch does not apply cleanly` — тогда нужно
обновить соответствующий файл в `patches/` под новый исходник.

## Ручной запуск

```sh
mkdir -p build/out
docker build -t openwrt-wr841n-builder:local -f build/Dockerfile build
docker run --rm -it \
  -e "LOCAL_UID=$(id -u)" \
  -e "LOCAL_GID=$(id -g)" \
  -e "OPENWRT_VERSION=v25.12.7" \
  -v "$PWD:/src:ro" \
  -v "$PWD/build/out:/out" \
  openwrt-wr841n-builder:local
```

## Файлы

- `Dockerfile` — Ubuntu 24.04 с зависимостями сборки OpenWrt.
- `entrypoint.sh` — клонирование, патчи, сборка, проверка размера и выгрузка
  артефактов в `/out`; сама сборка выполняется не от root.
- `build.sh` — сборка образа и запуск одноразового контейнера.
