// Поиск флешек и нативная установка Ventoy из вшитых в приложение файлов.
// Ventoy ставится своим консольным режимом (без окна и без скачивания).

const os = require('os');
const fs = require('fs');
const path = require('path');
const { app } = require('electron');
const { execFile, spawn } = require('child_process');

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

// Сборка спасательной среды WinPE (нужен Windows ADK + дополнение WinPE).
// Собирает Aristocrat_WinPE.iso прямо в папку ISO на флешке.
async function buildWinpe(isoDir) {
  const kits = 'C:\\Program Files (x86)\\Windows Kits\\10\\Assessment and Deployment Kit';
  const dandi = path.join(kits, 'Deployment Tools', 'DandISetEnv.bat');
  if (!fs.existsSync(dandi)) {
    return { built: false, reason: 'не найден Windows ADK (нужны ADK и дополнение WinPE).' };
  }
  const script = path.join(winpeDir(), 'build-winpe.ps1');
  if (!fs.existsSync(script)) return { built: false, reason: 'сборщик WinPE отсутствует.' };
  const bat = path.join(os.tmpdir(), 'arist-winpe-' + Date.now() + '.bat');
  fs.writeFileSync(bat,
    '@echo off\r\n' +
    'call "' + dandi + '"\r\n' +
    'powershell -NoProfile -ExecutionPolicy Bypass -File "' + script + '" -Out "' + isoDir + '"\r\n');
  const code = await runCode('cmd', ['/c', bat]);
  try { fs.rmSync(bat, { force: true }); } catch (e) { /* ignore */ }
  if (code === 0) return { built: true };
  return { built: false, reason: 'сборка не удалась (код ' + code + '). Проверьте, что установлено дополнение WinPE для ADK.' };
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
    let winpeNote = '';
    if (opts.winpe) {
      say(90, 'Собираю спасательную среду WinPE — это может занять несколько минут...');
      const r = await buildWinpe(path.join(root, 'ISO'));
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
