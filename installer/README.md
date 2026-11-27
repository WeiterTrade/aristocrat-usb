# Установщик Aristocrat USB (приложение)

Настольное приложение на Electron. Интерфейс — как на макетах (тёмная тема,
бирюзовый акцент). Собирается в настоящие бинарники:

- **Windows:** `Aristocrat-USB-Setup-*.exe` (установка) и
  `Aristocrat-USB-Portable-*.exe` (портативная версия).
- **Linux:** `Aristocrat-USB-*.AppImage`, `*.deb`, `*.rpm`.

Готовые файлы берутся из [релизов](https://github.com/WeiterTrade/aristocrat-usb/releases)
или из артефактов вкладки Actions (их собирает CI на Windows и Linux).

## Что делает

Окно со своей рамкой (без системного окна Windows): выбор флешки, галочки,
имя флешки, кнопка «Установить» и полоса прогресса. По нажатию **нативно**
ставит флешку и копирует меню, тему и инструменты.

Ventoy **вшит в приложение** и ставится своим консольным режимом — без
скачивания и без открытия окна Ventoy. Всё происходит внутри программы.

Если отмечена **«Спасательная среда Windows (WinPE)»**, установщик на Windows
дополнительно собирает `Aristocrat_WinPE.iso` и кладёт его в папку ISO на флешке —
тогда при загрузке появляется пункт «Спасение», который открывает мастер.
Для этой сборки нужен установленный **Windows ADK + дополнение WinPE** (иначе
установщик честно сообщит, что среда не собрана, а остальное сделает).

## Сборка вручную (на машине с нужной ОС)

```bash
cd installer
npm install
npm run dist:win     # на Windows → .exe в installer/dist
npm run dist:linux   # на Linux  → AppImage/deb/rpm в installer/dist
```

Перед сборкой запускается `npm run prep`: `prepare-payload` собирает
`resources/payload` (что кладётся на флешку), а `fetch-ventoy` скачивает Ventoy
под текущую ОС в `resources/ventoy`, чтобы вшить его в приложение. Оба шага
вызываются автоматически из `dist:*`.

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
