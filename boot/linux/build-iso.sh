#!/bin/bash
# Aristocrat Linux — сборка спасательного live-образа через Debian live-build.
# Запускать на Debian/Ubuntu от root (нужен для debootstrap/монтирования).
#   sudo boot/linux/build-iso.sh [рабочая_папка]
# Результат: Aristocrat_Linux.iso в текущей папке.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
OVERLAY="$HERE/overlay"
WORK="${1:-$PWD/_lbwork}"
OUT="${OUT:-$PWD/Aristocrat_Linux.iso}"

command -v lb >/dev/null 2>&1 || { echo "Нет live-build (apt-get install live-build)"; exit 1; }

rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

# Базовая конфигурация образа
lb config \
  --mode debian \
  --distribution bookworm \
  --security false \
  --firmware-chroot false \
  --firmware-binary false \
  --architectures amd64 \
  --binary-images iso-hybrid \
  --bootloaders grub-pc,grub-efi \
  --debian-installer false \
  --apt-indices false \
  --memtest none \
  --archive-areas "main contrib non-free non-free-firmware" \
  --mirror-bootstrap "http://deb.debian.org/debian" \
  --mirror-chroot "http://deb.debian.org/debian" \
  --mirror-chroot-security "http://security.debian.org/debian-security" \
  --mirror-binary "http://deb.debian.org/debian" \
  --mirror-binary-security "http://security.debian.org/debian-security" \
  --parent-mirror-bootstrap "http://deb.debian.org/debian" \
  --parent-mirror-chroot "http://deb.debian.org/debian" \
  --parent-mirror-chroot-security "http://security.debian.org/debian-security" \
  --parent-mirror-binary "http://deb.debian.org/debian" \
  --parent-mirror-binary-security "http://security.debian.org/debian-security" \
  --bootappend-live "boot=live components quiet splash username=user hostname=aristocrat" \
  --iso-application "Aristocrat Linux" \
  --iso-publisher "Aristocrat TEAM" \
  --iso-volume "ARISTOLINUX"

# Наши пакеты, файлы, хуки, loopback.cfg
cp -a "$OVERLAY/." config/

# Сборка
lb build

iso="$(ls -1 *.iso | head -n1)"
[ -n "$iso" ] || { echo "ISO не собран"; exit 1; }
mv -f "$iso" "$OUT"
echo "Готово: $OUT"
ls -la "$OUT"
