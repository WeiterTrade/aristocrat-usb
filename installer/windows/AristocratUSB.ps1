<#
  Aristocrat USB — графический установщик для Windows.
  Окно в стиле проекта: выбор флешки, галочки, имя, кнопка Установить.
  Ставит Ventoy и копирует на флешку меню, тему и спасательные инструменты.

  Запуск: двойной клик по "Запустить установщик.cmd" (нужны права администратора).
  Либо:   powershell -ExecutionPolicy Bypass -STA -File AristocratUSB.ps1
#>

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent (Split-Path -Parent $ScriptDir)

# --- Поднять права администратора, если их нет ---
$admin = ([Security.Principal.WindowsPrincipal] `
          [Security.Principal.WindowsIdentity]::GetCurrent()
         ).IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)
if (-not $admin) {
    Start-Process powershell.exe -Verb RunAs `
        -ArgumentList "-ExecutionPolicy Bypass -STA -File `"$($MyInvocation.MyCommand.Path)`""
    return
}

# --- Загрузить окно из XAML ---
$xamlPath = Join-Path $ScriptDir 'ui.xaml'
[xml]$xaml = Get-Content -Path $xamlPath -Raw -Encoding UTF8
$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [System.Windows.Markup.XamlReader]::Load($reader)

$Drives     = $win.FindName('Drives')
$RefreshBtn = $win.FindName('RefreshBtn')
$InstallBtn = $win.FindName('InstallBtn')
$Progress   = $win.FindName('Progress')
$Status     = $win.FindName('Status')
$LabelBox   = $win.FindName('LabelBox')
$OptWinPE   = $win.FindName('OptWinPE')
$OptLinux   = $win.FindName('OptLinux')
$OptTools   = $win.FindName('OptTools')

function Set-Status([string]$text, [int]$percent = -1) {
    $Status.Text = $text
    if ($percent -ge 0) { $Progress.Value = $percent }
    $win.Dispatcher.Invoke([System.Windows.Threading.DispatcherPriority]::Render, [action] {})
}

function Load-Drives {
    $Drives.Items.Clear()
    $disks = @(Get-Disk | Where-Object { $_.BusType -eq 'USB' } | Sort-Object Number)
    if ($disks.Count -eq 0) {
        $Drives.Items.Add([pscustomobject]@{ Display = 'USB-флешки не найдены — вставьте и нажмите Обновить'; Number = -1 }) | Out-Null
    } else {
        foreach ($d in $disks) {
            $gb = [math]::Round($d.Size / 1GB, 1)
            $model = ($d.FriendlyName, 'USB-накопитель' -ne $null)[0]
            $Drives.Items.Add([pscustomobject]@{ Display = "Диск $($d.Number) — $model — $gb ГБ"; Number = $d.Number }) | Out-Null
        }
    }
    $Drives.SelectedIndex = 0
}

function Get-VentoyWindows {
    Set-Status 'Ищу последнюю версию Ventoy...' 10
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $hdr = @{ 'User-Agent' = 'aristocrat-usb' }
    $rel = Invoke-RestMethod 'https://api.github.com/repos/ventoy/Ventoy/releases/latest' -Headers $hdr
    $asset = $rel.assets | Where-Object { $_.name -match 'ventoy-.*-windows\.zip$' } | Select-Object -First 1
    if (-not $asset) { throw 'Не нашёл сборку Ventoy для Windows.' }
    $work = Join-Path $env:TEMP ("aristocrat_" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $zip = Join-Path $work $asset.name
    Set-Status "Скачиваю Ventoy ($($asset.name))..." 25
    Invoke-WebRequest $asset.browser_download_url -OutFile $zip -Headers $hdr
    Expand-Archive -Path $zip -DestinationPath $work -Force
    $exe = Get-ChildItem -Path $work -Recurse -Filter 'Ventoy2Disk.exe' | Select-Object -First 1
    if (-not $exe) { throw 'Не нашёл Ventoy2Disk.exe в архиве.' }
    return @{ Work = $work; Exe = $exe.FullName }
}

function Copy-Payload([string]$root, [string]$label) {
    Set-Status 'Копирую меню, тему и инструменты...' 85
    New-Item -ItemType Directory -Force -Path "$root\ventoy","$root\ISO","$root\RESCUE","$root\TOOLS" | Out-Null
    Copy-Item "$RepoRoot\boot\ventoy\ventoy.json" "$root\ventoy\ventoy.json" -Force
    if (Test-Path "$root\ventoy\theme") { Remove-Item "$root\ventoy\theme" -Recurse -Force }
    Copy-Item "$RepoRoot\boot\ventoy\theme" "$root\ventoy\theme" -Recurse -Force

    if ($OptTools.IsChecked) {
        $cp866 = [System.Text.Encoding]::GetEncoding(866)
        foreach ($name in @('reanimator.bat', 'README.txt')) {
            $src = Join-Path $RepoRoot "rescue\scripts\$name"
            if (Test-Path $src) {
                $t = [System.IO.File]::ReadAllText($src, [System.Text.Encoding]::UTF8) -replace "`r?`n", "`r`n"
                [System.IO.File]::WriteAllText((Join-Path "$root\TOOLS" $name), $t, $cp866)
            }
        }
        if (Test-Path "$RepoRoot\rescue\wizard") {
            Copy-Item "$RepoRoot\rescue\wizard" "$root\TOOLS\wizard" -Recurse -Force
        }
    }
    try { Set-Volume -DriveLetter ($root.TrimEnd(':')) -NewFileSystemLabel $label -ErrorAction SilentlyContinue } catch { }
}

function Do-Install {
    $sel = $Drives.SelectedItem
    if (-not $sel -or $sel.Number -lt 0) {
        [System.Windows.MessageBox]::Show('Сначала выберите флешку.', 'Aristocrat USB') | Out-Null
        return
    }
    $label = if ([string]::IsNullOrWhiteSpace($LabelBox.Text)) { 'ARISTOCRAT' } else { $LabelBox.Text.Trim() }
    $ans = [System.Windows.MessageBox]::Show(
        "Все данные на диске $($sel.Number) будут стёрты. Продолжить?",
        'Подтверждение', 'YesNo', 'Warning')
    if ($ans -ne 'Yes') { return }

    $InstallBtn.IsEnabled = $false
    $RefreshBtn.IsEnabled = $false
    try {
        $vt = Get-VentoyWindows
        Set-Status 'Открылся установщик Ventoy — выберите эту флешку и нажмите Install, затем закройте окно.' 60
        Start-Process -FilePath $vt.Exe -Wait

        Set-Status 'Ищу раздел данных на флешке...' 75
        Start-Sleep -Seconds 2
        $vol = Get-Partition -DiskNumber $sel.Number -ErrorAction SilentlyContinue |
               Get-Volume -ErrorAction SilentlyContinue |
               Where-Object { $_.DriveLetter -and $_.FileSystemType -in @('exFAT','FAT32','NTFS') } |
               Select-Object -First 1
        if (-not $vol) {
            $dl = [Microsoft.VisualBasic.Interaction]::InputBox('Не нашёл автоматически. Буква диска флешки?', 'Aristocrat USB', 'E')
            $vol = Get-Volume -DriveLetter $dl.TrimEnd(':')
        }
        $root = "$($vol.DriveLetter):"
        Copy-Payload -root $root -label $label

        Set-Status "Готово. Флешка $label собрана. Образы ОС кладите в $root\ISO." 100
        [System.Windows.MessageBox]::Show("Готово! Флешка собрана.`nОбразы ОС кладите в папку ISO на флешке ($root\ISO).", 'Aristocrat USB') | Out-Null
        if ($vt.Work -and (Test-Path $vt.Work)) { Remove-Item $vt.Work -Recurse -Force -ErrorAction SilentlyContinue }
    }
    catch {
        Set-Status "Ошибка: $($_.Exception.Message)" 0
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Ошибка', 'OK', 'Error') | Out-Null
    }
    finally {
        $InstallBtn.IsEnabled = $true
        $RefreshBtn.IsEnabled = $true
    }
}

Add-Type -AssemblyName Microsoft.VisualBasic
$RefreshBtn.Add_Click({ Load-Drives })
$InstallBtn.Add_Click({ Do-Install })

Load-Drives
$win.ShowDialog() | Out-Null
