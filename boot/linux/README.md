# Aristocrat Linux — спасательная среда (live-образ)

Лёгкая live-система на Debian (Openbox + PCManFM) с инструментами восстановления:
**testdisk/photorec** (поиск удалённых файлов), **ddrescue** (клон битых дисков),
**gparted**, ntfs-3g/exfat, smartmontools. Автологин в рабочий стол, сеть.

## Print Screen → флешка
Клавиша **Print Screen** сохраняет снимок экрана прямо на флешку:
`RESCUE/screenshots/` на разделе данных (метка `ARISTDATA`). Снимок делает
`aristo-screenshot` (от пользователя), запись на раздел — `aristo-save-usb`
(root через sudo, монтирует/перемонтирует раздел на запись).

## Сборка
Собирается в CI (`.github/workflows/linux-iso.yml`) и публикуется в релиз
`linux-latest` как `Aristocrat_Linux.iso`. Установщик докачивает его в папку ISO.

Локально (Debian/Ubuntu, root):
```
sudo apt-get install live-build
sudo boot/linux/build-iso.sh
```

## Загрузка
Наш GRUB грузит образ через loopback с `findiso` (см. `overlay/includes.binary/
boot/grub/loopback.cfg`). Файл кладётся внутрь ISO и подхватывается меню.
