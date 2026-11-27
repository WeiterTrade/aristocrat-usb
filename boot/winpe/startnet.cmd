@echo off
rem ================================================================
rem  Aristocrat USB — автозапуск мастера в WinPE.
rem  Кладётся в WinPE как System32\startnet.cmd (заменяет штатный).
rem ================================================================
wpeinit

rem Ищем флешку с мастером по всем буквам дисков.
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
  if exist "%%D:\TOOLS\wizard\wizard.hta" (
    start "" mshta.exe "%%D:\TOOLS\wizard\wizard.hta"
    goto :done
  )
)

echo Мастер Aristocrat USB не найден на флешке.
echo Откройте командную строку и запустите reanimator.bat из папки TOOLS.
:done
