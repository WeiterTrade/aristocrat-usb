#!/usr/bin/env bash
#
# Aristocrat USB — сборка загрузочной флешки под Linux.
#
# Что делает:
#   1. Скачивает последнюю версию Ventoy с GitHub.
#   2. Ставит Ventoy на указанную флешку (UEFI + BIOS, Secure Boot).
#   3. Копирует на неё меню, тему и скрипты, создаёт папки ISO/RESCUE/TOOLS.
#
# Образы ОС (WinPE, SystemRescue и т.п.) вы потом просто кладёте в папку ISO.
#
# Запуск:  sudo ./build-usb.sh /dev/sdX
# Внимание: ВСЕ данные на флешке будут стёрты.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LABEL="ARISTOCRAT"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

err() { printf '\033[31mОшибка:\033[0m %s\n' "$*" >&2; exit 1; }
info() { printf '\033[36m==>\033[0m %s\n' "$*"; }

[ "$(id -u)" -eq 0 ] || err "Запустите через sudo."
DEV="${1:-}"
[ -n "$DEV" ] || err "Укажите флешку. Пример: sudo $0 /dev/sdX"
[ -b "$DEV" ] || err "$DEV — не блочное устройство."

for t in curl jq lsblk tar; do command -v "$t" >/dev/null || err "Нет утилиты: $t"; done

echo
info "Выбранное устройство:"
lsblk -d -o NAME,SIZE,MODEL,TRAN "$DEV" || true
echo
printf '\033[33mВСЕ данные на %s будут стёрты.\033[0m Введите имя устройства ещё раз для подтверждения: ' "$DEV"
read -r confirm
[ "$confirm" = "$DEV" ] || err "Не совпало, отмена."

# --- 1. Скачать последний Ventoy ---
info "Ищу последнюю версию Ventoy..."
URL="$(curl -fsSL https://api.github.com/repos/ventoy/Ventoy/releases/latest \
       | jq -r '.assets[].browser_download_url | select(test("ventoy-.*-linux\\.tar\\.gz$"))')"
[ -n "$URL" ] || err "Не нашёл ссылку на Ventoy (нет интернета?)."
info "Скачиваю: $(basename "$URL")"
curl -fL# "$URL" -o "$WORK/ventoy.tar.gz"
tar -xzf "$WORK/ventoy.tar.gz" -C "$WORK"
VTDIR="$(find "$WORK" -maxdepth 1 -type d -name 'ventoy-*' | head -1)"
[ -n "$VTDIR" ] || err "Не удалось распаковать Ventoy."

# --- 2. Установить Ventoy на флешку ---
info "Ставлю Ventoy на $DEV (Secure Boot, метка $LABEL)..."
# -I форсированная установка (стирание), -s Secure Boot, -L метка тома
sh "$VTDIR/Ventoy2Disk.sh" -I -s -L "$LABEL" "$DEV"

# --- 3. Найти раздел данных и скопировать файлы ---
sync; sleep 2
# первый раздел Ventoy — это exFAT с данными; nvme/mmc используют pN
if [[ "$DEV" =~ [0-9]$ ]]; then PART="${DEV}p1"; else PART="${DEV}1"; fi
[ -b "$PART" ] || err "Не нашёл раздел данных $PART."

MNT="$WORK/mnt"; mkdir -p "$MNT"
info "Монтирую $PART и копирую меню, тему и скрипты..."
mount "$PART" "$MNT"

mkdir -p "$MNT/ventoy" "$MNT/ISO" "$MNT/RESCUE" "$MNT/TOOLS"
cp "$REPO_DIR/boot/ventoy/ventoy.json" "$MNT/ventoy/ventoy.json"
rm -rf "$MNT/ventoy/theme"
cp -r "$REPO_DIR/boot/ventoy/theme" "$MNT/ventoy/theme"
# Скрипт хранится в UTF-8 (читаемый на GitHub); на флешку кладём рабочую
# копию в CP866 с CRLF — так его правильно показывает консоль Windows.
if command -v iconv >/dev/null; then
    iconv -f UTF-8 -t CP866//TRANSLIT "$REPO_DIR/rescue/scripts/reanimator.bat" | sed 's/$/\r/' > "$MNT/TOOLS/reanimator.bat"
    iconv -f UTF-8 -t CP866//TRANSLIT "$REPO_DIR/rescue/scripts/README.txt"     | sed 's/$/\r/' > "$MNT/TOOLS/README.txt"
else
    cp "$REPO_DIR/rescue/scripts/reanimator.bat" "$MNT/TOOLS/"
    cp "$REPO_DIR/rescue/scripts/README.txt"     "$MNT/TOOLS/"
fi

sync
umount "$MNT"
info "Готово. Флешка Aristocrat USB собрана."
echo "   Положите образы ОС (WinPE, SystemRescue, Windows, Ubuntu) в папку ISO на флешке."
