# Установщик Aristocrat USB (приложение)

Настольное приложение на Electron. Интерфейс — как на макетах (тёмная тема,
бирюзовый акцент). Собирается в настоящие бинарники:

- **Windows:** `Aristocrat-USB-Setup-*.exe` (установка) и
  `Aristocrat-USB-Portable-*.exe` (портативная версия).
- **Linux:** `Aristocrat-USB-*.AppImage`, `*.deb`, `*.rpm`.

Готовые файлы берутся из [релизов](https://github.com/WeiterTrade/aristocrat-usb/releases)
или из артефактов вкладки Actions (их собирает CI на Windows и Linux).

## Что делает

Окно: выбор флешки, галочки (среды, утилиты), имя флешки, кнопка «Установить»
и полоса прогресса. По нажатию скачивает Ventoy, ставит его на флешку и копирует
меню, тему и спасательные инструменты (мастер + reanimator).

## Сборка вручную (на машине с нужной ОС)

```bash
cd installer
npm install
npm run dist:win     # на Windows → .exe в installer/dist
npm run dist:linux   # на Linux  → AppImage/deb/rpm в installer/dist
```

Перед сборкой `npm run prepare-payload` собирает `resources/payload` —
содержимое, которое приложение кладёт на флешку (вызывается автоматически).

## Структура

| Путь | Что это |
| --- | --- |
| `src/main/main.js` | Главный процесс Electron |
| `src/main/ventoy.js` | Поиск флешек, установка Ventoy, копирование payload |
| `src/renderer/` | Интерфейс окна (HTML/CSS/JS) |
| `scripts/prepare-payload.js` | Сборка payload из репозитория |
| `build/` | Иконки приложения |

## Примечание про права

Запись на флешку требует прав администратора (Windows — манифест
requireAdministrator; Linux — Ventoy запускается через `pkexec`).
