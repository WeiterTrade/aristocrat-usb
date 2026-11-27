// Поиск флешек и нативная установка Ventoy из вшитых в приложение файлов.
// Ventoy ставится своим консольным режимом (без окна и без скачивания).

const os = require('os');
const fs = require('fs');
const path = require('path');
const https = require('https');
const { app } = require('electron');
const { execFile, spawn } = require('child_process');

// Ссылки Microsoft на установщики Windows ADK и дополнения WinPE (fwlink).
// Если ссылка перестанет работать, установщик подскажет открыть aka.ms/adk.
const ADK_URL = 'https://go.microsoft.com/fwlink/?linkid=2289980';
const ADK_WINPE_URL = 'https://go.microsoft.com/fwlink/?linkid=2289981';

function httpsDownload(url, dest) {
  return new Promise((resolve, reject) => {
    https.get(url, { headers: { 'User-Agent': 'aristocrat-usb' } }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume();
        return resolve(httpsDownload(res.headers.location, dest));
      }
      if (res.statusCode !== 200) { res.resume(); return reject(new Error('HTTP ' + res.statusCode)); }
      const file = fs.createWriteStream(dest);
      res.pipe(file);
      file.on('finish', () => file.close(() => resolve(dest)));
      file.on('error', reject);
    }).on('error', reject);
  });
}

function ventoyDir() {
  return app.isPackaged
    ? path.join(process.resourcesPath, 'ventoy')
    : path.join(__dirname, '..', '..', 'resources', 'ventoy');
}

function winpeDir() {
  return app.isPackaged
    ? path.join(process.resourcesPath, 'winpe')
    : path.join(__dirname, '..', '..', 'resources', 'winpe');
}

var ADK_ROOT = 'C:\\Program Files (x86)\\Windows Kits\\10\\Assessment and Deployment Kit';
var ADK_DANDI = ADK_ROOT + '\\Deployment Tools\\DandISetEnv.bat';            // ставится с ADK
var ADK_COPYPE = ADK_ROOT + '\\Windows Preinstallation Environment\\copype.cmd'; // ставится с дополнением WinPE

// Скачать и тихо доставить то из (ADK / дополнение WinPE), чего не хватает.
async function ensureAdk(say) {
  var needAdk = !fs.existsSync(ADK_DANDI);
  var needPe = !fs.existsSync(ADK_COPYPE);
  if (!needAdk && !needPe) return { ok: true };
  var work = fs.mkdtempSync(path.join(os.tmpdir(), 'adk-'));

  if (needAdk) {
    say(90, 'Скачиваю установщик Windows ADK...');
    var adk = path.join(work, 'adksetup.exe');
    try { await httpsDownload(ADK_URL, adk); }
    catch (e) { return { ok: false, reason: 'не удалось скачать ADK (откройте aka.ms/adk вручную).' }; }
    say(92, 'Устанавливаю Windows ADK (это надолго)...');
    var c1 = await runCode(adk, ['/quiet', '/norestart', '/features', 'OptionId.DeploymentTools']);
    if (c1 !== 0 && c1 !== 3010) return { ok: false, reason: 'установка ADK не удалась (код ' + c1 + ').' };
  }

  if (needPe) {
    say(94, 'Скачиваю дополнение WinPE...');
    var pe = path.join(work, 'adkwinpesetup.exe');
    try { await httpsDownload(ADK_WINPE_URL, pe); }
    catch (e) { return { ok: false, reason: 'не удалось скачать дополнение WinPE (откройте aka.ms/adkwinpeaddons).' }; }
    say(95, 'Устанавливаю дополнение WinPE (это надолго)...');
    var c2 = await runCode(pe, ['/quiet', '/norestart', '/features', 'OptionId.WindowsPreinstallationEnvironment']);
    if (c2 !== 0 && c2 !== 3010) return { ok: false, reason: 'установка дополнения WinPE не удалась (код ' + c2 + ').' };
  }

  try { fs.rmSync(work, { recursive: true, force: true }); } catch (e) { /* ignore */ }
  if (!fs.existsSync(ADK_DANDI)) return { ok: false, reason: 'ADK установлен не полностью — перезапустите установщик.' };
  if (!fs.existsSync(ADK_COPYPE)) return { ok: false, reason: 'дополнение WinPE установлено не полностью — перезапустите установщик.' };
  return { ok: true };
}

// Сборка спасательной среды WinPE. Чего не хватает из ADK/WinPE — ставит сам.
async function buildWinpe(isoDir, say) {
  var a = await ensureAdk(say);
  if (!a.ok) return { built: false, reason: a.reason };
  var script = path.join(winpeDir(), 'build-winpe.ps1');
  if (!fs.existsSync(script)) return { built: false, reason: 'сборщик WinPE отсутствует.' };

  // Выгружаем драйверы этого компьютера, чтобы в WinPE работали тачпад, диски и сеть.
  say(96, 'Собираю драйверы этого компьютера для среды...');
  var drv = path.join(os.tmpdir(), 'arist-drv-' + Date.now());
  try { fs.mkdirSync(drv, { recursive: true }); } catch (e) { /* ignore */ }
  try { await runCode('cmd', ['/c', 'dism /online /export-driver /destination:"' + drv + '"']); } catch (e) { /* ignore */ }
  var drvArg = '';
  try { if (fs.readdirSync(drv).length > 0) drvArg = ' -Drivers "' + drv + '"'; } catch (e) { /* ignore */ }

  say(97, 'Собираю образ WinPE (несколько минут)...');
  var logFile = path.join(path.parse(isoDir).root, 'aristocrat-winpe-build.log');
  var bat = path.join(os.tmpdir(), 'arist-winpe-' + Date.now() + '.bat');
  fs.writeFileSync(bat,
    '@echo off\r\n' +
    'call "' + ADK_DANDI + '"\r\n' +
    'powershell -NoProfile -ExecutionPolicy Bypass -File "' + script + '" -Out "' + isoDir + '"' + drvArg + ' > "' + logFile + '" 2>&1\r\n');
  var code = await runCode('cmd', ['/c', bat]);
  try { fs.rmSync(bat, { force: true }); } catch (e) { /* ignore */ }
  if (code === 0) return { built: true };
  return { built: false, reason: 'сборка образа не удалась (код ' + code + '). Лог: ' + logFile };
}

function run(cmd, args, opts) {
  return new Promise((resolve, reject) => {
    execFile(cmd, args, Object.assign({ maxBuffer: 1024 * 1024 * 16 }, opts), (err, stdout, stderr) => {
      if (err) { err.stdout = stdout; err.stderr = stderr; return reject(err); }
      resolve(String(stdout));
    });
  });
}

function runCode(cmd, args, opts) {
  return new Promise((resolve) => {
    const p = spawn(cmd, args, Object.assign({ stdio: 'ignore' }, opts));
    p.on('error', () => resolve(-1));
    p.on('close', (code) => resolve(code === null ? -1 : code));
  });
}

function findFile(dir, name) {
  if (!fs.existsSync(dir)) return null;
  const stack = [dir];
  while (stack.length) {
    const cur = stack.pop();
    for (const e of fs.readdirSync(cur, { withFileTypes: true })) {
      const full = path.join(cur, e.name);
      if (e.isDirectory()) stack.push(full);
      else if (e.name.toLowerCase() === name.toLowerCase()) return full;
    }
  }
  return null;
}

// ------------------------------------------------------------------
// Поиск флешек
// ------------------------------------------------------------------
async function listDrives() {
  if (process.platform === 'win32') {
    const ps = "Get-Disk | Where-Object { $_.BusType -eq 'USB' } | Select-Object Number,FriendlyName,Size | ConvertTo-Json -Compress";
    let out = '';
    try { out = await run('powershell.exe', ['-NoProfile', '-Command', ps]); } catch (e) { return []; }
    if (!out.trim()) return [];
    let data = JSON.parse(out);
    if (!Array.isArray(data)) data = [data];
    return data.map((d) => ({
      device: String(d.Number),
      display: `Диск ${d.Number} — ${d.FriendlyName || 'USB-накопитель'} — ${(d.Size / 1e9).toFixed(1)} ГБ`
    }));
  }
  if (process.platform === 'linux') {
    let out = '';
    try { out = await run('lsblk', ['-J', '-b', '-o', 'NAME,SIZE,MODEL,TRAN,TYPE,RM']); } catch (e) { return []; }
    const tree = JSON.parse(out);
    const res = [];
    for (const d of tree.blockdevices || []) {
      if (d.type === 'disk' && (d.tran === 'usb' || d.rm === true || d.rm === '1')) {
        res.push({
          device: `/dev/${d.name}`,
          display: `/dev/${d.name} — ${d.model ? d.model.trim() : 'USB'} — ${(Number(d.size) / 1e9).toFixed(1)} ГБ`
        });
      }
    }
    return res;
  }
  return [];
}

// ------------------------------------------------------------------
// Копирование payload на флешку
// ------------------------------------------------------------------
function copyPayload(root, payloadDir, opts) {
  for (const e of fs.readdirSync(payloadDir, { withFileTypes: true })) {
    if (!opts.tools && e.name === 'TOOLS') continue;
    fs.cpSync(path.join(payloadDir, e.name), path.join(root, e.name), { recursive: true });
  }
}

// Windows: autorun.inf с иконкой + скрытие служебного (видимы только ISO/RESCUE/TOOLS)
async function finalizeFlashWin(root) {
  try {
    fs.writeFileSync(path.join(root, 'autorun.inf'),
      '[autorun]\r\nicon=aristocrat.ico\r\nlabel=Aristocrat USB\r\n', 'latin1');
  } catch (e) { /* ignore */ }
  const hide = ['ventoy', 'autorun.inf', 'aristocrat.ico', 'aristocrat_log.txt'];
  for (const h of hide) {
    const p = path.join(root, h);
    if (fs.existsSync(p)) { try { await runCode('attrib', ['+h', '+s', p]); } catch (e) { /* ignore */ } }
  }
}

async function winDataRoot(diskNumber, label) {
  const ps =
    `$v = Get-Partition -DiskNumber ${diskNumber} -ErrorAction SilentlyContinue | ` +
    `Get-Volume -ErrorAction SilentlyContinue | ` +
    `Where-Object { $_.DriveLetter } | Select-Object -First 1; ` +
    `if ($v) { try { Set-Volume -DriveLetter $v.DriveLetter -NewFileSystemLabel '${label}' -ErrorAction SilentlyContinue } catch {}; $v.DriveLetter }`;
  const out = (await run('powershell.exe', ['-NoProfile', '-Command', ps])).trim();
  if (!out) throw new Error('Не нашёл раздел данных флешки после установки.');
  return out.charAt(0) + ':\\';
}

async function linuxDataRoot(device) {
  const part = /[0-9]$/.test(device) ? `${device}p1` : `${device}1`;
  try { await run('udisksctl', ['mount', '-b', part]); } catch (e) { /* возможно уже смонтирован */ }
  const out = await run('lsblk', ['-J', '-o', 'NAME,MOUNTPOINT', part]);
  const tree = JSON.parse(out);
  const mp = tree.blockdevices && tree.blockdevices[0] && tree.blockdevices[0].mountpoint;
  if (!mp) throw new Error('Не удалось смонтировать раздел данных флешки.');
  return mp;
}

// ------------------------------------------------------------------
// Установка (нативно, из вшитого Ventoy)
// ------------------------------------------------------------------
async function install(opts, payloadDir, onProgress) {
  const say = (percent, text) => onProgress({ percent, text });
  const vdir = ventoyDir();

  if (process.platform === 'win32') {
    const exe = findFile(vdir, 'Ventoy2Disk.exe');
    if (!exe) throw new Error('Ventoy не найден в сборке приложения.');
    say(20, 'Устанавливаю Ventoy на флешку...');
    // Консольный режим Ventoy: тихая установка на физический диск, без окна.
    const code = await runCode(exe, ['VTOYCLI', '/I', '/PhyDrive:' + opts.device], { cwd: path.dirname(exe) });
    if (code !== 0) throw new Error('Установка Ventoy не удалась (код ' + code + ').');
    say(70, 'Ищу раздел данных флешки...');
    await new Promise((r) => setTimeout(r, 2500));
    const root = await winDataRoot(opts.device, opts.label || 'ARISTOCRAT');
    say(85, 'Копирую меню, тему и инструменты...');
    copyPayload(root, payloadDir, opts);
    await finalizeFlashWin(root);
    let winpeNote = '';
    if (opts.winpe) {
      say(90, 'Готовлю спасательную среду WinPE — при первом разе поставится Windows ADK, это надолго...');
      const r = await buildWinpe(path.join(root, 'ISO'), say);
      winpeNote = r.built
        ? ' Спасательная среда собрана — при загрузке появится пункт «Спасение».'
        : ' Спасательная среда НЕ собрана: ' + r.reason;
    }
    say(100, `Готово. Флешка собрана (${root}).` + winpeNote);
  } else if (process.platform === 'linux') {
    const sh = findFile(vdir, 'Ventoy2Disk.sh');
    if (!sh) throw new Error('Ventoy не найден в сборке приложения.');
    try { fs.chmodSync(sh, 0o755); } catch (e) { /* ignore */ }
    say(20, 'Устанавливаю Ventoy (нужен пароль администратора)...');
    const code = await runCode('pkexec', ['sh', sh, '-I', '-L', (opts.label || 'ARISTOCRAT'), opts.device]);
    if (code !== 0) throw new Error('Установка Ventoy отменена или не удалась.');
    say(70, 'Монтирую раздел данных...');
    await new Promise((r) => setTimeout(r, 1500));
    const root = await linuxDataRoot(opts.device);
    say(88, 'Копирую меню, тему и инструменты...');
    copyPayload(root, payloadDir, opts);
    say(100, `Готово. Флешка собрана (${root}). Образы ОС кладите в папку ISO.`);
  } else {
    throw new Error('Эта система не поддерживается.');
  }
}

module.exports = { listDrives, install };
