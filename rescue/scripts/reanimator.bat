@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 866 >nul 2>&1
title REANIMATOR
color 1F

rem ================================================================
rem  REANIMATOR v1.0 - спасение файлов из нерабочей Windows
rem  Запуск: из командной строки среды восстановления Windows 7/8/10/11
rem  или из любого WinPE - например, Sergei Strelec, Hiren's BootCD PE.
rem ================================================================

set "HERE=%~dp0"
set "USB=%~d0"
set "WIN="
set "ROBO="
set "ERRS=0"
if not defined TEMP set "TEMP=%SystemRoot%\TEMP"
if not exist "%TEMP%\" set "TEMP=%HERE%"

if exist "%HERE%tools\robocopy.exe" set "ROBO=%HERE%tools\robocopy.exe"
if not defined ROBO if exist "%SystemRoot%\System32\robocopy.exe" set "ROBO=%SystemRoot%\System32\robocopy.exe"
if defined ROBO (set "TOOL=robocopy") else (set "TOOL=xcopy - упрощённый режим")

rem --- списки исключений для запасного режима xcopy ---
set "XEX1=%TEMP%\rean_x1.txt"
set "XEX3=%TEMP%\rean_x3.txt"
>"%XEX1%" echo \AppData\
>>"%XEX1%" echo \Application Data\
>>"%XEX1%" echo \Local Settings\
>"%XEX3%" echo \Windows\
>>"%XEX3%" echo \Program Files
>>"%XEX3%" echo \ProgramData\
>>"%XEX3%" echo \$Recycle.Bin\
>>"%XEX3%" echo \System Volume Information\
>>"%XEX3%" echo \AppData\
>>"%XEX3%" echo \Application Data\
>>"%XEX3%" echo \Local Settings\
>>"%XEX3%" echo pagefile.sys
>>"%XEX3%" echo hiberfil.sys

cls
echo.
echo  ============================================================
echo    РЕАНИМАТОР - спасение файлов из нерабочей Windows
echo  ============================================================
echo.
echo   Программа копирует ваши файлы на флешку.
echo   На диске с Windows она НИЧЕГО не меняет, пока вы сами
echo   не выберете пункт 9 - ремонт.
echo.
echo   Важно: флешка должна быть в NTFS или exFAT.
echo   На FAT32 не поместятся файлы больше 4 ГБ - длинные видео.
echo.
pause

call :findwin
set "DSTROOT=%USB%"
if /i "%DSTROOT%"=="X:" call :chgdst
if /i "%DSTROOT%"=="%WIN%" call :chgdst
call :setdst

rem ================================================================
:menu
call :freespace
cls
echo.
echo  ============================================================
echo    РЕАНИМАТОР - спасение файлов
echo  ============================================================
echo    Откуда - диск:   %WIN%
echo    Куда сохраняем:  %DST%
echo    Свободно:        %FREE%
echo    Копировщик:      %TOOL%
echo  ------------------------------------------------------------
echo    СПАСЕНИЕ ФАЙЛОВ
echo    1. Личные файлы всех пользователей
echo       Рабочий стол, Документы, Фото, Видео, Музыка, Загрузки
echo    2. Любая папка по пути, например D:\Фото
echo    3. Весь диск целиком, кроме Windows и программ
echo    4. Копировать мышкой через окно Блокнота
echo.
echo    НАСТРОЙКИ
echo    5. Показать все диски
echo    6. Сменить диск-источник
echo    7. Сменить место сохранения
echo.
echo    ДИАГНОСТИКА И РЕМОНТ
echo    8. Проверить диск - только чтение
echo    9. Ремонт загрузки - ТОЛЬКО после сохранения файлов
echo.
echo    0. Выход
echo  ============================================================
set "CH="
set /p "CH=  Ваш выбор: "
if "%CH%"=="1" goto opt1
if "%CH%"=="2" goto opt2
if "%CH%"=="3" goto opt3
if "%CH%"=="4" goto opt4
if "%CH%"=="5" goto opt5
if "%CH%"=="6" goto opt6
if "%CH%"=="7" goto opt7
if "%CH%"=="8" goto opt8
if "%CH%"=="9" goto repair
if "%CH%"=="0" goto quit
goto menu

rem ================================================================
:opt1
if exist "%WIN%\Users\" goto opt1ok
echo.
echo  На диске %WIN% нет папки Users. Выберите другой диск - пункт 6.
pause
goto menu
:opt1ok
echo.
echo  В AppData\Roaming хранятся закладки браузеров, почта Thunderbird,
echo  сохранения некоторых игр, настройки программ.
set "ROAM=0"
call :yesno "  Копировать ещё и AppData\Roaming?" && set "ROAM=1"
call :prepdst || goto menu
set "ERRS=0"
for /d %%U in ("%WIN%\Users\*") do call :copyuser "%%~fU" "%%~nxU"
call :done
goto menu

:copyuser
echo.
echo  ==== Пользователь: %~2 ====
set "RX=/XD AppData "Application Data" "Local Settings" /XF ntuser.* UsrClass.*"
set "XEX=%XEX1%"
call :copy "%~1" "%DST%\Users\%~2"
if not "%ROAM%"=="1" goto :eof
if not exist "%~1\AppData\Roaming\" goto :eof
set "RX="
set "XEX="
call :copy "%~1\AppData\Roaming" "%DST%\Users\%~2\AppData_Roaming"
goto :eof

rem ================================================================
:opt2
echo.
echo  Введите полный путь к папке. Примеры:
echo     D:\Фото
echo     C:\Users\Ivan\Desktop
echo  Буквы дисков здесь могут отличаться от привычных - см. пункт 5.
set "P="
set /p "P=  Путь: "
if not defined P goto menu
set "P=%P:"=%"
if "%P:~-1%"=="\" set "P=%P:~0,-1%"
if "%P:~2%"=="" goto opt2root
if exist "%P%\" goto opt2ok
echo  Папка не найдена: "%P%"
pause
goto menu
:opt2root
echo  Это корень диска - используйте пункт 6 и затем пункт 3.
pause
goto menu
:opt2ok
set "PN="
for %%A in ("%P%") do set "PN=%%~nxA"
if not defined PN set "PN=folder"
call :prepdst || goto menu
set "ERRS=0"
set "RX="
set "XEX="
call :copy "%P%" "%DST%\Folders\%PN%"
call :done
goto menu

rem ================================================================
:opt3
if /i not "%DSTROOT%"=="%WIN%" goto opt3go
echo.
echo  Нельзя копировать диск сам в себя. Смените место сохранения - пункт 7.
pause
goto menu
:opt3go
echo.
echo  Будет скопировано ВСЁ с диска %WIN%, кроме папок Windows,
echo  Program Files, ProgramData, корзины и служебных файлов.
echo  Это может занять много места и времени.
call :yesno "  Продолжить?" || goto menu
call :prepdst || goto menu
set "ERRS=0"
set "DL=%WIN:~0,1%"
set "RX=/XD "%WIN%\Windows" "%WIN%\Program Files" "%WIN%\Program Files (x86)" "%WIN%\ProgramData" "%WIN%\$Recycle.Bin" "%WIN%\System Volume Information" "%WIN%\Recovery" "%WIN%\Boot" "%WIN%\MSOCache" "%WIN%\Config.Msi" "%WIN%\PerfLogs" AppData "Application Data" "Local Settings" /XF pagefile.sys hiberfil.sys swapfile.sys ntuser.* UsrClass.* bootmgr BOOTNXT"
set "XEX=%XEX3%"
call :copy "%WIN%\\" "%DST%\Disk_%DL%"
call :done
goto menu

rem ================================================================
:opt4
echo.
echo  Сейчас откроется Блокнот. В нём: Файл - Открыть.
echo  Внизу в поле "Тип файлов" выберите "Все файлы".
echo  Теперь это окно работает как проводник:
echo    правой кнопкой по файлу или папке - Копировать,
echo    затем перейти на флешку - правой кнопкой - Вставить.
echo  Большие папки так копируются без индикатора - наберитесь терпения.
start "" notepad.exe
pause
goto menu

:opt5
call :listvol
pause
goto menu

:opt6
call :listvol
call :askwin2
goto menu

:opt7
call :chgdst
goto menu

rem ================================================================
:opt8
echo.
echo  Проверка БЕЗ исправлений, ничего не меняет.
echo  Если диск щёлкает, скрежещет или проверка идёт очень медленно -
echo  прервите Ctrl+C: диск умирает. Тогда сразу спасайте
echo  самые важные папки по одной через пункт 2.
pause
chkdsk %WIN%
pause
goto menu

rem ================================================================
:repair
set "CFG=%WIN%\Windows\System32\config"
cls
echo.
echo  ============================================================
echo    РЕМОНТ. Делайте ТОЛЬКО после того, как файлы сохранены.
echo  ============================================================
echo    1. Восстановить реестр из копии RegBack
echo       - частая причина ошибки CorruptFile в Windows 7
echo    2. Исправить ошибки файловой системы - chkdsk /f
echo    3. Проверить системные файлы Windows - sfc
echo    4. Восстановить загрузчик - bootrec
echo    5. Откат на точку восстановления - rstrui
echo    6. Отменить пункт 1 - вернуть реестр как был
echo    0. Назад
echo  ============================================================
set "CH="
set /p "CH=  Ваш выбор: "
if "%CH%"=="1" goto rb
if "%CH%"=="2" goto r_chk
if "%CH%"=="3" goto r_sfc
if "%CH%"=="4" goto r_boot
if "%CH%"=="5" goto r_rst
if "%CH%"=="6" goto rbundo
if "%CH%"=="0" goto menu
goto repair

:rb
if exist "%CFG%\RegBack\SYSTEM" goto rb1
echo  Резервной копии реестра нет: %CFG%\RegBack
pause
goto repair
:rb1
echo.
echo  Резервные копии реестра - смотрите на даты:
dir "%CFG%\RegBack"
set "BAD=0"
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do call :rbcheck "%CFG%\RegBack\%%H"
if "%BAD%"=="0" goto rb2
echo  Копии пустые или неполные - восстановить реестр этим способом нельзя.
pause
goto repair
:rb2
echo  Текущий реестр будет сохранён в config\REANIMATOR_BAK,
echo  отменить можно через пункт 6.
call :yesno "  Заменить реестр копией из RegBack?" || goto repair
if not exist "%CFG%\REANIMATOR_BAK\" md "%CFG%\REANIMATOR_BAK"
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do if not exist "%CFG%\REANIMATOR_BAK\%%H" copy /y "%CFG%\%%H" "%CFG%\REANIMATOR_BAK\%%H" >nul
set "BAD=0"
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do if not exist "%CFG%\REANIMATOR_BAK\%%H" set "BAD=1"
if "%BAD%"=="0" goto rb3
echo  Не удалось сделать копию текущего реестра. Отмена, ничего не изменено.
pause
goto repair
:rb3
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do copy /y "%CFG%\RegBack\%%H" "%CFG%\%%H"
echo.
echo  Готово. Закройте окно и перезагрузите компьютер.
pause
goto repair

:rbcheck
if not exist "%~1" set "BAD=1"
if not exist "%~1" goto :eof
if "%~z1"=="0" set "BAD=1"
goto :eof

:rbundo
if exist "%CFG%\REANIMATOR_BAK\SYSTEM" goto rbundo1
echo  Копии нет - пункт 1 не выполнялся.
pause
goto repair
:rbundo1
call :yesno "  Вернуть реестр, который был до пункта 1?" || goto repair
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do copy /y "%CFG%\REANIMATOR_BAK\%%H" "%CFG%\%%H"
pause
goto repair

:r_chk
echo  На умирающем диске chkdsk /f может сделать хуже. Файлы уже сохранены?
call :yesno "  Запустить chkdsk %WIN% /f?" || goto repair
chkdsk %WIN% /f
pause
goto repair

:r_sfc
echo  Проверка может идти 10-30 минут.
sfc /scannow /offbootdir=%WIN%\ /offwindir=%WIN%\Windows
pause
goto repair

:r_boot
call :yesno "  Перезаписать загрузчик?" || goto repair
bootrec /fixmbr
bootrec /fixboot
bootrec /rebuildbcd
pause
goto repair

:r_rst
echo  Откат меняет только системные файлы и программы,
echo  личные документы, фото и видео не трогает.
echo  Прерывать процесс нельзя.
rstrui.exe /offline:%WIN%\Windows
pause
goto repair

rem ================================================================
rem  ПОДПРОГРАММЫ
rem ================================================================
:copy
rem %1 - откуда, %2 - куда; доп. ключи в RX, исключения xcopy в XEX
echo.
echo  Копирую: "%~1"
echo       в: "%~2"
if not defined ROBO goto copy_x
"%ROBO%" "%~1" "%~2" /E /XJ /R:1 /W:1 /NP /NDL %RX% /LOG+:"%DST%\log.txt" /TEE
set "RC=%ERRORLEVEL%"
attrib -h -s "%~2" >nul 2>&1
if %RC% GEQ 8 set /a ERRS+=1
if %RC% GEQ 8 echo  ВНИМАНИЕ: часть файлов не скопирована - см. log.txt
goto :eof
:copy_x
if defined XEX xcopy "%~1" "%~2\" /E /C /I /Y /K /EXCLUDE:%XEX%
if not defined XEX xcopy "%~1" "%~2\" /E /C /I /Y /K
if errorlevel 1 set /a ERRS+=1
attrib -h -s "%~2" >nul 2>&1
goto :eof

:done
echo.
echo  ============================================================
if "%ERRS%"=="0" echo    ГОТОВО. Файлы лежат в %DST%
if not "%ERRS%"=="0" echo    ГОТОВО, но были ошибки: %ERRS%. Подробности: %DST%\log.txt
echo  ============================================================
pause
goto :eof

:prepdst
if not exist "%DST%\" md "%DST%" >nul 2>&1
if exist "%DST%\" exit /b 0
echo  ОШИБКА: не удаётся создать папку %DST%
echo  Флешка заполнена или защищена от записи?
pause
exit /b 1

:yesno
set "ANS="
set /p "ANS=%~1 [Y/N]: "
if /i "%ANS%"=="Y" exit /b 0
if /i "%ANS%"=="YES" exit /b 0
if "%ANS%"=="д" exit /b 0
if "%ANS%"=="Д" exit /b 0
exit /b 1

:findwin
cls
echo.
echo  Ищу диск с Windows...
echo.
set "N=0"
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do if /i not "%%D:"=="%USB%" if exist "%%D:\Windows\System32\config\SYSTEM" call :addwin %%D:
if "%N%"=="0" goto askwin
if not "%N%"=="1" goto pickwin
set "WIN=%W1%"
echo  Windows найдена на диске %WIN%
echo  В среде восстановления буквы часто сдвинуты - это нормально.
pause
goto :eof
:pickwin
echo.
set "SEL="
set /p "SEL=  Найдено несколько систем. Введите номер: "
set "WIN="
if defined SEL call set "WIN=%%W%SEL%%%"
if not defined WIN goto findwin
goto :eof
:askwin
echo  Windows автоматически не найдена. Список дисков:
call :listvol
:askwin2
set "L="
set /p "L=  Буква диска с вашими файлами, например D: "
if not defined L goto askwin2
set "L=%L:~0,1%:"
if exist "%L%\" goto askwin3
echo  Диск %L% не найден.
goto askwin2
:askwin3
set "WIN=%L%"
goto :eof

:addwin
set /a N+=1
set "W%N%=%~1"
echo    [%N%]  %~1\
goto :eof

:chgdst
echo.
echo  Куда сохранять файлы? Список дисков:
call :listvol
:chgdst2
set "L="
set /p "L=  Буква диска для сохранения, например E: "
if not defined L goto chgdst2
set "L=%L:~0,1%:"
if exist "%L%\" goto chgdst3
echo  Диск %L% не найден.
goto chgdst2
:chgdst3
set "DSTROOT=%L%"
call :setdst
goto :eof

:setdst
set "K=1"
:dstloop
if not exist "%DSTROOT%\RESCUE_%K%\" goto dstok
set /a K+=1
goto dstloop
:dstok
set "DST=%DSTROOT%\RESCUE_%K%"
goto :eof

:listvol
echo list volume>"%TEMP%\rean_dp.txt"
diskpart /s "%TEMP%\rean_dp.txt"
del "%TEMP%\rean_dp.txt" >nul 2>&1
goto :eof

:freespace
set "FREE=?"
for /f "tokens=*" %%L in ('dir /-c "%DSTROOT%\" 2^>nul') do set "FREE=%%L"
goto :eof

:quit
del "%XEX1%" "%XEX3%" >nul 2>&1
endlocal
exit /b 0
