# Спасательная среда Windows (WinPE)

Своя WinPE-среда, которая загружается с флешки и сразу открывает мастер.

## Как собрать (одной командой)

WinPE собирается из официальных файлов Microsoft на машине сборки, поэтому в
репозитории её образа нет (распространять готовую WinPE нельзя юридически).

1. Установить **Windows ADK** и дополнение **WinPE**.
2. Открыть **«Deployment and Imaging Tools Environment»** от администратора.
3. Запустить сборщик:
   ```
   powershell -ExecutionPolicy Bypass -File build-winpe.ps1 -Out D:\ISO
   ```
   (при необходимости драйверы: `-Drivers C:\Drivers\RST`)
4. Готовый `Aristocrat_WinPE.iso` положить в папку `ISO` на флешке — пункт меню
   «Спасение — рабочий стол Windows» загрузит среду и сам откроет мастер.

`build-winpe.ps1` сам добавляет нужные компоненты (HTA, скрипты, WMI, PowerShell,
BitLocker, FMAPI), прописывает `startnet.cmd` и собирает ISO.

Мастер (`wizard.hta`) и `reanimator.bat` лежат на самой флешке в `TOOLS`, поэтому в
образ их включать не нужно — `startnet.cmd` находит их по буквам дисков при загрузке.
