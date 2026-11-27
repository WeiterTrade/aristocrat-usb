<#
  Aristocrat USB — сборка спасательной среды WinPE.

  Делает Aristocrat_WinPE.iso: WinPE с нужными компонентами (HTA/скрипты/WMI/
  PowerShell/BitLocker) и нашим startnet.cmd, который при загрузке сам запускает
  мастер (wizard.hta лежит на флешке в TOOLS\wizard).

  ТРЕБУЕТСЯ: Windows + Windows ADK с дополнением WinPE.
  Запускать ИЗ «Среды средств развёртывания и работы с образами» (Deployment and
  Imaging Tools Environment) от администратора — тогда в PATH есть copype, dism,
  MakeWinPEMedia, а переменная WinPERoot указывает на компоненты.

  Пример:
    .\build-winpe.ps1 -Out D:\ISO
    .\build-winpe.ps1 -Out D:\ISO -Drivers C:\Drivers\RST
#>

param(
  [string]$Out = ".",
  [string]$Arch = "amd64",
  [string]$Work = "$env:TEMP\AristocratWinPE",
  [string]$Drivers = "",
  [string]$MediaOut = ""
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Info($m){ Write-Host "==> $m" -ForegroundColor Cyan }
function Die($m){ Write-Host "Ошибка: $m" -ForegroundColor Red; exit 1 }

# --- проверки окружения ---
foreach ($t in @("copype.cmd","dism.exe","MakeWinPEMedia.cmd")) {
  if (-not (Get-Command $t -ErrorAction SilentlyContinue)) {
    Die "Не найдено: $t. Запустите скрипт из 'Deployment and Imaging Tools Environment' (Windows ADK + WinPE)."
  }
}
if (-not $env:WinPERoot) { Die "Переменная WinPERoot не задана — запустите из среды средств ADK." }
$OCs = Join-Path $env:WinPERoot "$Arch\WinPE_OCs"
if (-not (Test-Path $OCs)) { Die "Не найдена папка компонентов WinPE: $OCs" }

$mount = Join-Path $Work "mount"
if (Test-Path $Work) { Remove-Item $Work -Recurse -Force }

Write-Host "WinPERoot = $env:WinPERoot"
Write-Host "OCs       = $OCs"

# --- 1. копия WinPE ---
Info "Создаю рабочую копию WinPE ($Arch)..."
& copype.cmd $Arch $Work
if ($LASTEXITCODE -ne 0) { Die "copype вернул код $LASTEXITCODE (проверьте дополнение WinPE для ADK)." }

$wim = Join-Path $Work "media\sources\boot.wim"
if (-not (Test-Path $wim)) { Die "copype не создал boot.wim." }

# --- 2. монтирую образ ---
Info "Монтирую boot.wim..."
New-Item -ItemType Directory -Force -Path $mount
& dism.exe /Mount-Image /ImageFile:$wim /Index:1 /MountDir:$mount

try {
  # --- 3. добавляю компоненты (порядок важен) ---
  $comps = @(
    "WinPE-WMI",
    "WinPE-NetFx",
    "WinPE-Scripting",
    "WinPE-PowerShell",
    "WinPE-StorageWMI",
    "WinPE-HTA",
    "WinPE-SecureStartup",
    "WinPE-FMAPI"
  )
  foreach ($c in $comps) {
    $cab = Join-Path $OCs "$c.cab"
    if (-not (Test-Path $cab)) { Write-Host "  пропуск (нет): $c" -ForegroundColor Yellow; continue }
    Info "Компонент $c"
    & dism.exe /Image:$mount /Add-Package /PackagePath:$cab
    $lang = Join-Path $OCs "en-us\$($c)_en-us.cab"
    if (Test-Path $lang) { & dism.exe /Image:$mount /Add-Package /PackagePath:$lang }
  }

  # --- 4. драйверы (необязательно) ---
  if ($Drivers -and (Test-Path $Drivers)) {
    Info "Добавляю драйверы из $Drivers"
    & dism.exe /Image:$mount /Add-Driver /Driver:$Drivers /Recurse /ForceUnsigned
  }

  # --- 5. мастер как ОБОЛОЧКА WinPE (без cmd, сразу на весь экран) ---
  Info "Встраиваю мастер и делаю его оболочкой WinPE"
  $aris = Join-Path $mount "Aristocrat"
  New-Item -ItemType Directory -Force -Path $aris | Out-Null
  $wiz = Join-Path $ScriptDir "wizard.hta"
  if (Test-Path $wiz) { Copy-Item $wiz (Join-Path $aris "wizard.hta") -Force }
  else { Write-Host "  ВНИМАНИЕ: wizard.hta не найден рядом со сборщиком" -ForegroundColor Yellow }

  # winpeshl.ini: 1) wpeinit (драйверы/мышь) 2) мастер на весь экран.
  # Когда мастер закрывается (кнопка «Выход»), winpeshl завершается и WinPE
  # перезагружается — то есть возврат в загрузочное меню. Никакого cmd.
  $winpeshl = "[LaunchApps]`r`n" +
    "%SYSTEMROOT%\System32\wpeinit.exe`r`n" +
    "%SYSTEMROOT%\System32\mshta.exe, `"X:\Aristocrat\wizard.hta`"`r`n"
  Set-Content -Path (Join-Path $mount "Windows\System32\winpeshl.ini") -Value $winpeshl -Encoding Ascii -NoNewline

  # startnet.cmd оставляем на случай, если winpeshl.ini будет удалён
  Copy-Item (Join-Path $ScriptDir "startnet.cmd") (Join-Path $mount "Windows\System32\startnet.cmd") -Force
}
finally {
  Info "Сохраняю образ..."
  & dism.exe /Unmount-Image /MountDir:$mount /Commit
}

# --- 6. вывод ---
if ($MediaOut -ne "") {
  # Загрузочные файлы WinPE (для нашего загрузчика GRUB через wimboot/chainload)
  Info "Копирую загрузочные файлы WinPE в $MediaOut"
  if (Test-Path $MediaOut) { Remove-Item $MediaOut -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $MediaOut | Out-Null
  Copy-Item (Join-Path $Work "media\*") $MediaOut -Recurse -Force
  if (-not (Test-Path (Join-Path $MediaOut "sources\boot.wim"))) { Die "boot.wim не скопирован." }
} else {
  if (-not (Test-Path $Out)) { New-Item -ItemType Directory -Force -Path $Out }
  $iso = Join-Path $Out "Aristocrat_WinPE.iso"
  Info "Собираю ISO: $iso"
  & MakeWinPEMedia.cmd /ISO $Work $iso
  if ($LASTEXITCODE -ne 0) { Die "MakeWinPEMedia вернул код $LASTEXITCODE." }
  if (-not (Test-Path $iso)) { Die "ISO не создан." }
}

Remove-Item $Work -Recurse -Force -ErrorAction SilentlyContinue
Info "Готово."
