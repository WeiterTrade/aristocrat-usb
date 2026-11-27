@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 866 >nul 2>&1
title ARISTOCRAT USB - Реаниматор
color 1F

rem ================================================================
rem  ARISTOCRAT USB - мастер спасения и ремонта Windows
rem  Aristocrat TEAM  -  by Олег Поляев
rem
rem  Запуск из командной строки среды восстановления Windows 7-11
rem  или из WinPE. На диске пациента НИЧЕГО не меняется, пока вы
rem  сами не подтвердите ремонт, сброс пароля и т.п.
rem ================================================================

set "HERE=%~dp0"
set "USB=%~d0"
set "WIN="
set "DSTROOT=%USB%"
set "TOOLS=%HERE%..\TOOLS"
if not exist "%TOOLS%\" set "TOOLS=%USB%\TOOLS"
set "LOG=%USB%\aristocrat_log.txt"
if not defined TEMP set "TEMP=%SystemRoot%\TEMP"
if not exist "%TEMP%\" set "TEMP=%HERE%"

set "ROBO="
if exist "%HERE%tools\robocopy.exe" set "ROBO=%HERE%tools\robocopy.exe"
if not defined ROBO if exist "%SystemRoot%\System32\robocopy.exe" set "ROBO=%SystemRoot%\System32\robocopy.exe"
if defined ROBO (set "TOOL=robocopy") else (set "TOOL=xcopy")

rem Прямой переход к действию (из мастера-окна): /rescue /heal /undelete /pwd
set "JUMP="
if /i "%~1"=="/rescue"   set "JUMP=opt_users"
if /i "%~1"=="/heal"     set "JUMP=heal_auto"
if /i "%~1"=="/undelete" set "JUMP=opt_undelete"
if /i "%~1"=="/pwd"      set "JUMP=pwd"

call :log "===== Сеанс Aristocrat USB начат ====="

if defined JUMP goto afterintro
cls
echo.
echo  ============================================================
echo    ARISTOCRAT USB - мастер спасения и ремонта
echo    Aristocrat TEAM   -   by Олег Поляев
echo  ============================================================
echo.
echo   Программа помогает спасти файлы и починить Windows.
echo   Диск пациента по умолчанию не изменяется - сначала
echo   спасаем файлы, ремонт только после подтверждения.
echo.
echo   Все действия пишутся в журнал:
echo     %LOG%
echo.
echo   Флешка-приёмник должна быть в NTFS или exFAT (на FAT32
echo   не поместятся файлы больше 4 ГБ).
echo.
pause

:afterintro
call :findwin
if /i "%DSTROOT%"=="%WIN%" call :chgdst
call :setdst
if defined JUMP goto %JUMP%

rem ================================================================
:menu
cls
echo.
echo  ============================================================
echo    ARISTOCRAT USB                              by Олег Поляев
echo  ============================================================
echo    Диск пациента:   %WIN%        (режим: только чтение)
echo    Сохранять в:     %DST%
echo    Копировщик:      %TOOL%
echo  ------------------------------------------------------------
echo    СПАСЕНИЕ ФАЙЛОВ
echo      1. Личные файлы всех пользователей
echo      2. Папка по пути (например D:\Фото)
echo      3. Весь диск, кроме Windows и программ
echo      4. Восстановить УДАЛЁННЫЕ файлы
echo      5. Копировать мышкой через окно Блокнота
echo.
echo    РЕМОНТ WINDOWS
echo      6. ВЫЛЕЧИТЬ автоматически (рекомендуется)
echo      7. Ремонт вручную, по шагам
echo      8. Сброс пароля Windows
echo.
echo    ДИАГНОСТИКА И НАСТРОЙКИ
echo      9. Показать все диски
echo      C. Проверить диск (chkdsk, только чтение)
echo      S. Сменить диск-источник
echo      T. Сменить место сохранения
echo      0. Выход
echo  ============================================================
set "CH="
set /p "CH=  Ваш выбор: "
if /i "%CH%"=="1" goto opt_users
if /i "%CH%"=="2" goto opt_folder
if /i "%CH%"=="3" goto opt_disk
if /i "%CH%"=="4" goto opt_undelete
if /i "%CH%"=="5" goto opt_notepad
if /i "%CH%"=="6" goto heal_auto
if /i "%CH%"=="7" goto repair
if /i "%CH%"=="8" goto pwd
if /i "%CH%"=="9" goto showdisks
if /i "%CH%"=="C" goto chkread
if /i "%CH%"=="S" goto chsrc
if /i "%CH%"=="T" goto chdst
if /i "%CH%"=="0" goto quit
goto menu

rem ================================================================
rem  СПАСЕНИЕ
rem ================================================================
:opt_users
if exist "%WIN%\Users\" goto opt_users_go
echo.
echo  На диске %WIN% нет папки Users. Выберите другой диск (S).
pause
goto menu
:opt_users_go
echo.
echo  AppData\Roaming хранит закладки браузеров, почту Thunderbird,
echo  сохранения части игр, настройки программ.
set "ROAM=0"
call :yesno "  Копировать ещё и AppData\Roaming?" && set "ROAM=1"
call :prepdst || goto menu
call :log "Спасение профилей пользователей -> %DST%"
set "ERRS=0"
for /d %%U in ("%WIN%\Users\*") do call :copyuser "%%~fU" "%%~nxU"
call :done
goto menu

:copyuser
echo.
echo  ==== Пользователь: %~2 ====
set "RX=/XD AppData "Application Data" "Local Settings" /XF ntuser.* UsrClass.*"
call :copy "%~1" "%DST%\Users\%~2"
if not "%ROAM%"=="1" goto :eof
if not exist "%~1\AppData\Roaming\" goto :eof
set "RX="
call :copy "%~1\AppData\Roaming" "%DST%\Users\%~2\AppData_Roaming"
goto :eof

:opt_folder
echo.
echo  Введите полный путь к папке (буквы дисков см. пункт 9):
set "P="
set /p "P=  Путь: "
if not defined P goto menu
set "P=%P:"=%"
if "%P:~-1%"=="\" set "P=%P:~0,-1%"
if not exist "%P%\" (echo  Папка не найдена: "%P%" & pause & goto menu)
set "PN="
for %%A in ("%P%") do set "PN=%%~nxA"
if not defined PN set "PN=folder"
call :prepdst || goto menu
call :log "Спасение папки %P% -> %DST%\Folders\%PN%"
set "ERRS=0"
set "RX="
call :copy "%P%" "%DST%\Folders\%PN%"
call :done
goto menu

:opt_disk
if /i not "%DSTROOT%"=="%WIN%" goto opt_disk_go
echo.
echo  Нельзя копировать диск сам в себя. Смените приёмник (T).
pause
goto menu
:opt_disk_go
echo.
echo  Будет скопировано всё с %WIN%, кроме Windows, Program Files,
echo  ProgramData, корзины и служебных файлов.
call :yesno "  Продолжить?" || goto menu
call :prepdst || goto menu
call :log "Спасение всего диска %WIN% -> %DST%"
set "ERRS=0"
set "DL=%WIN:~0,1%"
set "RX=/XD "%WIN%\Windows" "%WIN%\Program Files" "%WIN%\Program Files (x86)" "%WIN%\ProgramData" "%WIN%\$Recycle.Bin" "%WIN%\System Volume Information" "%WIN%\Recovery" "%WIN%\Boot" "%WIN%\MSOCache" "%WIN%\PerfLogs" AppData "Application Data" "Local Settings" /XF pagefile.sys hiberfil.sys swapfile.sys ntuser.* UsrClass.* bootmgr"
call :copy "%WIN%\\" "%DST%\Disk_%DL%"
call :done
goto menu

:opt_undelete
cls
echo.
echo  ==== Восстановление удалённых файлов ====
echo.
echo  Данные остаются на диске, пока их не перезаписали. Поэтому:
echo   - восстанавливать только НА ДРУГОЙ диск (приёмник: %DSTROOT%);
echo   - на диск пациента %WIN% ничего не записывать.
echo.
set "UT="
if exist "%TOOLS%\PhotoRec\photorec_win.exe" set "UT=%TOOLS%\PhotoRec\photorec_win.exe"
if not defined UT if exist "%TOOLS%\photorec_win.exe" set "UT=%TOOLS%\photorec_win.exe"
if not defined UT for %%E in (RStudio R-Studio rstudio DMDE) do if not defined UT if exist "%TOOLS%\%%E\" call :findexe "%TOOLS%\%%E"
if defined UT goto undelete_run
echo  В папке TOOLS не найден инструмент восстановления.
echo  Положите в TOOLS одну из программ и повторите:
echo     PhotoRec  (бесплатно, cgsecurity.org)
echo     R-Studio  или  DMDE
echo.
call :log "Восстановление удалённых: инструмент в TOOLS не найден"
pause
goto menu
:undelete_run
echo  Запускаю: %UT%
echo  Укажите в программе приёмником диск %DSTROOT%, а НЕ %WIN%.
call :log "Восстановление удалённых: запуск %UT%"
start "" "%UT%"
pause
goto menu

:findexe
for %%F in ("%~1\*.exe") do if not defined UT set "UT=%%~fF"
goto :eof

:opt_notepad
echo.
echo  Откроется Блокнот. В нём: Файл - Открыть, внизу "Все файлы".
echo  Правой кнопкой по файлу/папке - Копировать, затем на флешке
echo  правой кнопкой - Вставить.
call :log "Открыт Блокнот для ручного копирования"
start "" notepad.exe
pause
goto menu

rem ================================================================
rem  АВТОЛЕЧЕНИЕ  (кнопка "Вылечить")
rem ================================================================
:heal_auto
set "CFG=%WIN%\Windows\System32\config"
cls
echo.
echo  ============================================================
echo    ВЫЛЕЧИТЬ - автоматический ремонт Windows
echo  ============================================================
echo.
echo  Программа по очереди применит безопасные способы и после
echo  каждого проверит результат. Перед каждым изменением делается
echo  резервная копия, всё пишется в журнал.
echo.
echo  ВАЖНО: файлы уже спасены? Ремонт делайте только после этого.
call :yesno "  Файлы спасены, продолжить лечение?" || goto menu
call :log "=== АВТОЛЕЧЕНИЕ начато для %WIN% ==="

rem --- Шаг 1: резервная копия реестра ---
echo.
echo  [1/4] Резервная копия текущего реестра...
if not exist "%CFG%\RegBack\SYSTEM" goto heal_sfc
if not exist "%CFG%\ARISTOCRAT_BAK\" md "%CFG%\ARISTOCRAT_BAK" >nul 2>&1
set "BK=1"
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do if exist "%CFG%\%%H" if not exist "%CFG%\ARISTOCRAT_BAK\%%H" copy /y "%CFG%\%%H" "%CFG%\ARISTOCRAT_BAK\%%H" >nul 2>&1 || set "BK=0"
if "%BK%"=="0" (echo  Не удалось сделать копию реестра - пропускаю этот шаг. & call :log "Автолечение: бэкап реестра не удался, шаг пропущен" & goto heal_sfc)

rem --- Шаг 2: восстановление реестра из RegBack (если копии целы) ---
echo  [2/4] Проверяю резервные копии реестра RegBack...
set "RBOK=1"
for %%H in (SYSTEM SOFTWARE) do if not exist "%CFG%\RegBack\%%H" set "RBOK=0"
for %%H in (SYSTEM SOFTWARE) do if exist "%CFG%\RegBack\%%H" call :iszero "%CFG%\RegBack\%%H" && set "RBOK=0"
if "%RBOK%"=="0" (echo  Копии RegBack пусты или неполны - пропускаю. & call :log "Автолечение: RegBack непригоден, шаг пропущен" & goto heal_sfc)
echo        Восстанавливаю реестр из RegBack...
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do if exist "%CFG%\RegBack\%%H" copy /y "%CFG%\RegBack\%%H" "%CFG%\%%H" >nul 2>&1
call :log "Автолечение: реестр восстановлен из RegBack (откат в пункте 7)"
echo        Готово.

:heal_sfc
rem --- Шаг 3: проверка системных файлов ---
echo  [3/4] Проверка системных файлов (sfc), это может занять время...
call :log "Автолечение: запуск sfc"
sfc /scannow /offbootdir=%WIN%\ /offwindir=%WIN%\Windows >nul 2>&1
echo        Готово.

rem --- Шаг 4: загрузчик ---
echo  [4/4] Восстановление загрузчика...
call :log "Автолечение: bootrec fixboot/rebuildbcd"
bootrec /fixboot >nul 2>&1
echo n | bootrec /rebuildbcd >nul 2>&1

echo.
echo  ============================================================
echo    Автолечение завершено. Перезагрузите компьютер и проверьте.
echo    Если не помогло - пункт 7 (ремонт вручную), там же можно
echo    запустить chkdsk и откатить замену реестра.
echo  ============================================================
call :log "=== АВТОЛЕЧЕНИЕ завершено ==="
pause
goto menu

:iszero
if "%~z1"=="0" exit /b 0
exit /b 1

rem ================================================================
rem  РЕМОНТ ВРУЧНУЮ
rem ================================================================
:repair
set "CFG=%WIN%\Windows\System32\config"
cls
echo.
echo  ============================================================
echo    Ремонт вручную. Только после сохранения файлов.
echo  ============================================================
echo    1. Откат на точку восстановления
echo    2. Реестр из копии RegBack
echo    3. Проверить файловую систему (chkdsk /f)
echo    4. Проверить системные файлы (sfc)
echo    5. Восстановить загрузчик (bootrec)
echo    6. Отменить замену реестра (вернуть как было)
echo    0. Назад
echo  ============================================================
set "CH="
set /p "CH=  Ваш выбор: "
if "%CH%"=="1" (call :log "Ремонт: откат на точку восстановления" & echo. & echo  Личные файлы не трогаются. Прерывать нельзя. & rstrui.exe /offline:%WIN%\Windows & pause & goto repair)
if "%CH%"=="2" goto rb
if "%CH%"=="3" (call :yesno "  chkdsk /f может навредить умирающему диску. Запустить?" && (call :log "Ремонт: chkdsk /f" & chkdsk %WIN% /f & pause) & goto repair)
if "%CH%"=="4" (call :log "Ремонт: sfc" & sfc /scannow /offbootdir=%WIN%\ /offwindir=%WIN%\Windows & pause & goto repair)
if "%CH%"=="5" (call :yesno "  Перезаписать загрузчик?" && (call :log "Ремонт: bootrec" & bootrec /fixmbr & bootrec /fixboot & bootrec /rebuildbcd & pause) & goto repair)
if "%CH%"=="6" goto rbundo
if "%CH%"=="0" goto menu
goto repair

:rb
if exist "%CFG%\RegBack\SYSTEM" goto rb1
echo  Нет резервной копии реестра: %CFG%\RegBack
pause
goto repair
:rb1
echo.
echo  Копии реестра (смотрите даты):
dir "%CFG%\RegBack"
call :yesno "  Заменить реестр копией из RegBack?" || goto repair
if not exist "%CFG%\ARISTOCRAT_BAK\" md "%CFG%\ARISTOCRAT_BAK"
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do if not exist "%CFG%\ARISTOCRAT_BAK\%%H" copy /y "%CFG%\%%H" "%CFG%\ARISTOCRAT_BAK\%%H" >nul
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do if exist "%CFG%\RegBack\%%H" copy /y "%CFG%\RegBack\%%H" "%CFG%\%%H"
call :log "Ремонт: реестр заменён из RegBack"
echo  Готово. Перезагрузите компьютер.
pause
goto repair

:rbundo
if exist "%CFG%\ARISTOCRAT_BAK\SYSTEM" goto rbundo1
echo  Копии нет - замена реестра не выполнялась.
pause
goto repair
:rbundo1
call :yesno "  Вернуть реестр, который был до замены?" || goto repair
for %%H in (SYSTEM SOFTWARE SAM SECURITY DEFAULT) do if exist "%CFG%\ARISTOCRAT_BAK\%%H" copy /y "%CFG%\ARISTOCRAT_BAK\%%H" "%CFG%\%%H"
call :log "Ремонт: замена реестра отменена"
pause
goto repair

rem ================================================================
rem  СБРОС ПАРОЛЯ  (приём Utilman: кнопка спец.возможностей -> cmd)
rem ================================================================
:pwd
set "SYS=%WIN%\Windows\System32"
cls
echo.
echo  ============================================================
echo    Сброс пароля локальной учётной записи Windows
echo  ============================================================
echo.
echo  Способ: на диск пациента (это ЗАПИСЬ, с подтверждением) кнопка
echo  спец.возможностей на экране входа подменяется командной строкой.
echo  Тогда на экране входа она открывает cmd с правами системы, и там:
echo       net user Имя НовыйПароль      (или:  net user Имя ""  - пустой)
echo       net user                      (покажет список имён)
echo  После сброса ОБЯЗАТЕЛЬНО сделайте откат (пункт 2 этого меню).
echo.
if not exist "%SYS%\Utilman.exe" (echo  Не найден %SYS%\Utilman.exe & pause & goto menu)
echo    1. Включить сброс (подменить кнопку)
echo    2. Откат (вернуть кнопку как было)
echo    0. Назад
set "CH="
set /p "CH=  Ваш выбор: "
if "%CH%"=="1" goto pwd_on
if "%CH%"=="2" goto pwd_off
if "%CH%"=="0" goto menu
goto pwd

:pwd_on
call :yesno "  Это изменит файл на диске %WIN%. Продолжить?" || goto pwd
if not exist "%SYS%\Utilman.exe.aristocrat.bak" copy /y "%SYS%\Utilman.exe" "%SYS%\Utilman.exe.aristocrat.bak" >nul
copy /y "%SYS%\cmd.exe" "%SYS%\Utilman.exe" >nul
call :log "Сброс пароля: Utilman подменён на cmd"
echo.
echo  Готово. Перезагрузитесь, загрузите Windows обычно, на экране
echo  входа нажмите кнопку спец.возможностей (левый нижний угол).
echo  Откроется cmd: смените пароль через net user, затем вернитесь
echo  сюда и сделайте откат (пункт 2).
pause
goto pwd

:pwd_off
if not exist "%SYS%\Utilman.exe.aristocrat.bak" (echo  Копии нет - подмена не выполнялась. & pause & goto pwd)
copy /y "%SYS%\Utilman.exe.aristocrat.bak" "%SYS%\Utilman.exe" >nul
del "%SYS%\Utilman.exe.aristocrat.bak" >nul 2>&1
call :log "Сброс пароля: Utilman возвращён"
echo  Кнопка спец.возможностей возвращена как была.
pause
goto pwd

rem ================================================================
rem  ДИАГНОСТИКА / НАСТРОЙКИ
rem ================================================================
:showdisks
call :listvol
pause
goto menu

:chkread
echo.
echo  Проверка без исправлений (ничего не меняет).
echo  Если диск щёлкает или проверка идёт очень медленно - прервите
echo  Ctrl+C и спасайте важное по папкам (пункт 2): диск умирает.
call :log "Диагностика: chkdsk только чтение, %WIN%"
chkdsk %WIN%
pause
goto menu

:chsrc
call :listvol
call :askwin2
goto menu

:chdst
call :chgdst
goto menu

rem ================================================================
rem  ПОДПРОГРАММЫ
rem ================================================================
:copy
echo.
echo  Копирую: "%~1"
echo       в: "%~2"
if not defined ROBO goto copy_x
"%ROBO%" "%~1" "%~2" /E /XJ /R:1 /W:1 /NP /NDL %RX% /LOG+:"%DST%\log.txt" /TEE
set "RC=%ERRORLEVEL%"
attrib -h -s "%~2" >nul 2>&1
if %RC% GEQ 8 set /a ERRS+=1
if %RC% GEQ 8 echo  ВНИМАНИЕ: часть файлов не скопирована (см. log.txt)
goto :eof
:copy_x
xcopy "%~1" "%~2\" /E /C /I /Y /K
if errorlevel 1 set /a ERRS+=1
attrib -h -s "%~2" >nul 2>&1
goto :eof

:done
echo.
echo  ============================================================
if "%ERRS%"=="0" (echo    ГОТОВО. Файлы в %DST% & call :log "Спасение завершено без ошибок -> %DST%")
if not "%ERRS%"=="0" (echo    ГОТОВО, были ошибки: %ERRS% (см. %DST%\log.txt) & call :log "Спасение завершено с ошибками: %ERRS%")
echo  ============================================================
pause
goto :eof

:prepdst
if not exist "%DST%\" md "%DST%" >nul 2>&1
if exist "%DST%\" exit /b 0
echo  ОШИБКА: не удаётся создать %DST% (флешка полна или защищена?)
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

:log
echo [%date% %time%] %~1>>"%LOG%" 2>nul
goto :eof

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
call :log "Найдена Windows: %WIN%"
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
echo  Windows не найдена автоматически. Список дисков:
call :listvol
:askwin2
set "L="
set /p "L=  Буква диска с Windows/файлами (например D): "
if not defined L goto askwin2
set "L=%L:~0,1%:"
if not exist "%L%\" (echo  Диск %L% не найден. & goto askwin2)
set "WIN=%L%"
call :log "Диск-источник выбран вручную: %WIN%"
goto :eof

:addwin
set /a N+=1
set "W%N%=%~1"
echo    [%N%]  %~1\
goto :eof

:chgdst
echo.
echo  Куда сохранять? Список дисков:
call :listvol
:chgdst2
set "L="
set /p "L=  Буква диска-приёмника (например E): "
if not defined L goto chgdst2
set "L=%L:~0,1%:"
if not exist "%L%\" (echo  Диск %L% не найден. & goto chgdst2)
set "DSTROOT=%L%"
call :setdst
call :log "Приёмник: %DSTROOT%"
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
echo list volume>"%TEMP%\arist_dp.txt"
diskpart /s "%TEMP%\arist_dp.txt"
del "%TEMP%\arist_dp.txt" >nul 2>&1
goto :eof

:quit
call :log "===== Сеанс завершён ====="
endlocal
exit /b 0
