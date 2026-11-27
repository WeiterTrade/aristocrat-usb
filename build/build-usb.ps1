<#
  Aristocrat USB — сборка загрузочной флешки под Windows.

  Что делает:
    1. Скачивает последнюю версию Ventoy с GitHub.
    2. Открывает установщик Ventoy (графический) — вы выбираете флешку и ставите.
    3. Копирует на флешку меню, тему и скрипты, создаёт папки ISO/RESCUE/TOOLS.

  Образы ОС вы потом просто кладёте в папку ISO.

  Запуск (от администратора):
    powershell -ExecutionPolicy Bypass -File build-usb.ps1
#>

$ErrorActionPreference = 'Stop'
$RepoDir = Split-Path -Parent $PSScriptRoot
$Label   = 'ARISTOCRAT'

function Info($m) { Write-Host "==> $m" -ForegroundColor Cyan }
function Die($m)  { Write-Host "Ошибка: $m" -ForegroundColor Red; exit 1 }

# Права администратора
$admin = ([Security.Principal.WindowsPrincipal] `
          [Security.Principal.WindowsIdentity]::GetCurrent()
         ).IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)
if (-not $admin) { Die 'Запустите PowerShell от имени администратора.' }

$work = Join-Path $env:TEMP ("aristocrat_" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null

try {
    # --- 1. Скачать последний Ventoy ---
    Info 'Ищу последнюю версию Ventoy...'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $rel = Invoke-RestMethod 'https://api.github.com/repos/ventoy/Ventoy/releases/latest' `
                             -Headers @{ 'User-Agent' = 'aristocrat-usb' }
    $asset = $rel.assets | Where-Object { $_.name -match 'ventoy-.*-windows\.zip$' } | Select-Object -First 1
    if (-not $asset) { Die 'Не нашёл сборку Ventoy для Windows.' }

    $zip = Join-Path $work $asset.name
    Info "Скачиваю: $($asset.name)"
    Invoke-WebRequest $asset.browser_download_url -OutFile $zip -Headers @{ 'User-Agent' = 'aristocrat-usb' }
    Expand-Archive -Path $zip -DestinationPath $work -Force
    $vtExe = Get-ChildItem -Path $work -Recurse -Filter 'Ventoy2Disk.exe' | Select-Object -First 1
    if (-not $vtExe) { Die 'Не нашёл Ventoy2Disk.exe в архиве.' }

    # --- 2. Установка Ventoy (графическое окно) ---
    Info 'Открываю установщик Ventoy.'
    Write-Host '    В окне: выберите флешку (Device) и нажмите Install.' -ForegroundColor Yellow
    Write-Host '    ВНИМАНИЕ: все данные на флешке будут стёрты.' -ForegroundColor Yellow
    Write-Host '    После установки закройте окно Ventoy, чтобы продолжить.' -ForegroundColor Yellow
    Start-Process -FilePath $vtExe.FullName -Wait

    # --- 3. Найти раздел данных Ventoy ---
    Info 'Ищу раздел данных на флешке...'
    $vol = Get-Volume | Where-Object { $_.FileSystemLabel -in @('Ventoy', $Label) -and $_.DriveType -eq 'Removable' } |
           Select-Object -First 1
    if (-not $vol -or -not $vol.DriveLetter) {
        $dl = Read-Host 'Не нашёл автоматически. Введите букву диска флешки (например E)'
        $vol = Get-Volume -DriveLetter $dl.TrimEnd(':')
    }
    $root = "$($vol.DriveLetter):"
    Info "Раздел данных: $root"

    # Переименовать том
    try { Set-Volume -DriveLetter $vol.DriveLetter -NewFileSystemLabel $Label } catch { }

    # --- 4. Скопировать меню, тему, скрипты ---
    Info 'Копирую меню, тему и скрипты...'
    New-Item -ItemType Directory -Force -Path "$root\ventoy","$root\ISO","$root\RESCUE","$root\TOOLS" | Out-Null
    Copy-Item "$RepoDir\boot\ventoy\ventoy.json" "$root\ventoy\ventoy.json" -Force
    if (Test-Path "$root\ventoy\theme") { Remove-Item "$root\ventoy\theme" -Recurse -Force }
    Copy-Item "$RepoDir\boot\ventoy\theme" "$root\ventoy\theme" -Recurse -Force
    # Скрипт хранится в UTF-8; на флешку кладём копию в CP866 с CRLF,
    # чтобы консоль Windows показывала русский текст правильно.
    $cp866 = [System.Text.Encoding]::GetEncoding(866)
    foreach ($name in @('reanimator.bat', 'README.txt')) {
        $src = Join-Path $RepoDir "rescue\scripts\$name"
        if (Test-Path $src) {
            $text = [System.IO.File]::ReadAllText($src, [System.Text.Encoding]::UTF8)
            $text = $text -replace "`r?`n", "`r`n"
            [System.IO.File]::WriteAllText((Join-Path "$root\TOOLS" $name), $text, $cp866)
        }
    }

    Info 'Готово. Флешка Aristocrat USB собрана.'
    Write-Host "    Положите образы ОС (WinPE, SystemRescue, Windows, Ubuntu) в папку $root\ISO." -ForegroundColor Green
}
finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
