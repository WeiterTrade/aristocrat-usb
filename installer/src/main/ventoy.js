// Разметка флешки и раскладка собственного загрузчика GRUB (без Ventoy).
// Windows: GPT (EFI FAT32 + данные exFAT), GRUB для UEFI, WinPE через wimboot.

const os = require('os');
const fs = require('fs');
const path = require('path');
const https = require('https');
const { app } = require('electron');
const { execFile, spawn } = require('child_process');

function run(cmd, args, opts) {
  return new Promise((resolve, reject) => {
    execFile(cmd, args, Object.assign({ maxBuffer: 1024 * 1024 * 16 }, opts), (err, stdout) => {
      if (err) { err.stdout = stdout; return reject(err); }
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
// Запуск с захватом вывода в кодировке консоли Windows (CP866/ibm866).
function decodeOem(buf) {
  try { return new TextDecoder('ibm866').decode(buf || Buffer.alloc(0)); }
  catch (e) { return (buf || Buffer.alloc(0)).toString('latin1'); }
}
function runText(cmd, args, opts) {
  return new Promise((resolve) => {
    execFile(cmd, args, Object.assign({ encoding: 'buffer', maxBuffer: 1024 * 1024 * 16 }, opts), (err, stdout, stderr) => {
      const out = decodeOem(stdout) + decodeOem(stderr);
      const code = err && typeof err.code === 'number' ? err.code : (err ? 1 : 0);
      resolve({ code: code, out: out });
    });
  });
}
function httpsDownload(url, dest) {
  return new Promise((resolve, reject) => {
    https.get(url, { headers: { 'User-Agent': 'aristocrat-usb' } }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume(); return resolve(httpsDownload(res.headers.location, dest));
      }
      if (res.statusCode !== 200) { res.resume(); return reject(new Error('HTTP ' + res.statusCode)); }
      const f = fs.createWriteStream(dest);
      res.pipe(f);
      f.on('finish', () => f.close(() => resolve(dest)));
      f.on('error', reject);
    }).on('error', reject);
  });
}

function grubDir() {
  return app.isPackaged ? path.join(process.resourcesPath, 'grub')
                        : path.join(__dirname, '..', '..', 'resources', 'grub');
}
function winpeBuilderDir() {
  return app.isPackaged ? path.join(process.resourcesPath, 'winpe')
                        : path.join(__dirname, '..', '..', 'resources', 'winpe');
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
        res.push({ device: `/dev/${d.name}`, display: `/dev/${d.name} — ${d.model ? d.model.trim() : 'USB'} — ${(Number(d.size) / 1e9).toFixed(1)} ГБ` });
      }
    }
    return res;
  }
  return [];
}

// ------------------------------------------------------------------
// Windows ADK (для сборки WinPE)
// ------------------------------------------------------------------
const ADK_URL = 'https://go.microsoft.com/fwlink/?linkid=2289980';
const ADK_WINPE_URL = 'https://go.microsoft.com/fwlink/?linkid=2289981';
const ADK_ROOT = 'C:\\Program Files (x86)\\Windows Kits\\10\\Assessment and Deployment Kit';
const ADK_DANDI = ADK_ROOT + '\\Deployment Tools\\DandISetEnv.bat';
const ADK_COPYPE = ADK_ROOT + '\\Windows Preinstallation Environment\\copype.cmd';

async function ensureAdk(say) {
  const needAdk = !fs.existsSync(ADK_DANDI);
  const needPe = !fs.existsSync(ADK_COPYPE);
  if (!needAdk && !needPe) return { ok: true };
  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'adk-'));
  if (needAdk) {
    say(58, 'Скачиваю установщик Windows ADK...');
    const adk = path.join(work, 'adksetup.exe');
    try { await httpsDownload(ADK_URL, adk); } catch (e) { return { ok: false, reason: 'не удалось скачать ADK (aka.ms/adk).' }; }
    say(60, 'Устанавливаю Windows ADK (это надолго)...');
    const c1 = await runCode(adk, ['/quiet', '/norestart', '/features', 'OptionId.DeploymentTools']);
    if (c1 !== 0 && c1 !== 3010) return { ok: false, reason: 'установка ADK не удалась (код ' + c1 + ').' };
  }
  if (needPe) {
    say(62, 'Скачиваю дополнение WinPE...');
    const pe = path.join(work, 'adkwinpesetup.exe');
    try { await httpsDownload(ADK_WINPE_URL, pe); } catch (e) { return { ok: false, reason: 'не удалось скачать дополнение WinPE.' }; }
    say(64, 'Устанавливаю дополнение WinPE (это надолго)...');
    const c2 = await runCode(pe, ['/quiet', '/norestart', '/features', 'OptionId.WindowsPreinstallationEnvironment']);
    if (c2 !== 0 && c2 !== 3010) return { ok: false, reason: 'установка дополнения WinPE не удалась (код ' + c2 + ').' };
  }
  try { fs.rmSync(work, { recursive: true, force: true }); } catch (e) { /* ignore */ }
  if (!fs.existsSync(ADK_DANDI) || !fs.existsSync(ADK_COPYPE)) return { ok: false, reason: 'ADK/WinPE установлены не полностью — перезапустите установщик.' };
  return { ok: true };
}

// Сборка загрузочных файлов WinPE в mediaDir (через build-winpe.ps1 -MediaOut)
async function buildWinpeMedia(mediaDir, logFile, say) {
  const a = await ensureAdk(say);
  if (!a.ok) return { built: false, reason: a.reason };
  const script = path.join(winpeBuilderDir(), 'build-winpe.ps1');
  if (!fs.existsSync(script)) return { built: false, reason: 'сборщик WinPE отсутствует.' };

  say(70, 'Собираю драйверы этого компьютера для среды...');
  const drv = path.join(os.tmpdir(), 'arist-drv-' + Date.now());
  try { fs.mkdirSync(drv, { recursive: true }); } catch (e) { /* ignore */ }
  try { await runCode('cmd', ['/c', 'dism /online /export-driver /destination:"' + drv + '"']); } catch (e) { /* ignore */ }
  let drvArg = '';
  try { if (fs.readdirSync(drv).length > 0) drvArg = ' -Drivers "' + drv + '"'; } catch (e) { /* ignore */ }

  say(75, 'Собираю образ WinPE (несколько минут)...');
  const bat = path.join(os.tmpdir(), 'arist-winpe-' + Date.now() + '.bat');
  fs.writeFileSync(bat,
    '@echo off\r\n' +
    'call "' + ADK_DANDI + '"\r\n' +
    'powershell -NoProfile -ExecutionPolicy Bypass -File "' + script + '" -MediaOut "' + mediaDir + '"' + drvArg + ' > "' + logFile + '" 2>&1\r\n');
  const code = await runCode('cmd', ['/c', bat]);
  try { fs.rmSync(bat, { force: true }); } catch (e) { /* ignore */ }
  if (code === 0 && fs.existsSync(path.join(mediaDir, 'sources', 'boot.wim'))) return { built: true };
  return { built: false, reason: 'сборка образа не удалась (код ' + code + '). Лог: ' + logFile };
}

// ------------------------------------------------------------------
// Разметка и раскладка (Windows)
// ------------------------------------------------------------------
function freeLetters(n) {
  const order = 'WVUTSRQPONMLKJIHGFEDYZX'.split('');
  const res = [];
  for (const L of order) {
    if (!fs.existsSync(L + ':\\')) { res.push(L); if (res.length === n) break; }
  }
  return res;
}

async function partition(diskNumber, esp, data) {
  // MBR + FAT32(активный) для загрузки + exFAT для данных.
  // На съёмных флешках EFI-раздел на GPT Windows создавать не даёт (0x80004005).
  const script =
    'rescan\r\n' +
    'select disk ' + diskNumber + '\r\n' +
    'attributes disk clear readonly\r\n' +
    'online disk noerr\r\n' +
    'clean\r\n' +
    'create partition primary size=2560\r\n' +
    'format fs=fat32 quick label=ARISTEFI\r\n' +
    'active\r\n' +
    'assign letter=' + esp + '\r\n' +
    'create partition primary\r\n' +
    'format fs=exfat quick label=ARISTDATA\r\n' +
    'assign letter=' + data + '\r\n' +
    'exit\r\n';
  const sp = path.join(os.tmpdir(), 'arist-dp-' + Date.now() + '.txt');
  fs.writeFileSync(sp, script, 'latin1');
  const log = path.join(os.homedir(), 'aristocrat-diskpart.log');
  const r = await runText('diskpart', ['/s', sp]);
  try { fs.writeFileSync(log, 'Команды:\r\n' + script + '\r\n--- Вывод diskpart ---\r\n' + r.out, 'utf8'); } catch (e) { /* ignore */ }
  try { fs.rmSync(sp, { force: true }); } catch (e) { /* ignore */ }
  return { out: r.out, log: log };
}

// Раскладываем собранную среду WinPE на загрузочный FAT32-раздел так, чтобы
// диспетчер загрузки Windows (bootmgfw.efi) лежал рядом со своим BCD и GRUB мог
// передать ему управление через chainloader. Папку \EFI\Boot НЕ трогаем — там
// наш загрузчик GRUB (BOOTX64.EFI).
function deployWinpeToEsp(espRoot, mediaDir) {
  for (const e of fs.readdirSync(mediaDir, { withFileTypes: true })) {
    const src = path.join(mediaDir, e.name);
    if (e.name.toLowerCase() === 'efi') {
      for (const sub of fs.readdirSync(src, { withFileTypes: true })) {
        if (sub.name.toLowerCase() === 'boot') continue; // наш GRUB — не перезаписывать
        fs.cpSync(path.join(src, sub.name), path.join(espRoot, 'EFI', sub.name), { recursive: true });
      }
    } else {
      fs.cpSync(src, path.join(espRoot, e.name), { recursive: true });
    }
  }
  // UEFI-диспетчер загрузки Windows — из \EFI\Boot\bootx64.efi кладём в
  // \EFI\Microsoft\Boot\bootmgfw.efi (рядом с BCD) для chainloader.
  const srcMgr = path.join(mediaDir, 'EFI', 'Boot', 'bootx64.efi');
  if (fs.existsSync(srcMgr)) {
    const dstDir = path.join(espRoot, 'EFI', 'Microsoft', 'Boot');
    fs.mkdirSync(dstDir, { recursive: true });
    fs.copyFileSync(srcMgr, path.join(dstDir, 'bootmgfw.efi'));
  }
}

function copyPayload(root, payloadDir, opts) {
  for (const e of fs.readdirSync(payloadDir, { withFileTypes: true })) {
    if (!opts.tools && e.name === 'TOOLS') continue;
    fs.cpSync(path.join(payloadDir, e.name), path.join(root, e.name), { recursive: true });
  }
}

async function finalizeFlashWin(root, dataLetter, label, esp) {
  // имя тома (можно по-русски)
  try {
    await run('powershell.exe', ['-NoProfile', '-Command',
      "Set-Volume -DriveLetter " + dataLetter + " -NewFileSystemLabel '" + (label || 'ARISTOCRAT') + "' -ErrorAction SilentlyContinue"]);
  } catch (e) { /* ignore */ }
  // autorun.inf с иконкой
  try {
    fs.writeFileSync(path.join(root, 'autorun.inf'), '[autorun]\r\nicon=aristocrat.ico\r\nlabel=Aristocrat USB\r\n', 'latin1');
  } catch (e) { /* ignore */ }
  // прячем служебное (видимы только ISO/RESCUE/TOOLS)
  for (const h of ['.aristocrat-data', 'autorun.inf', 'aristocrat.ico', 'aristocrat_log.txt', 'aristocrat-install.log', 'aristocrat-winpe-build.log']) {
    const p = path.join(root, h);
    if (fs.existsSync(p)) { try { await runCode('attrib', ['+h', '+s', p]); } catch (e) { /* ignore */ } }
  }
  // убрать букву у EFI-раздела, чтобы не светился в проводнике
  try {
    const sp = path.join(os.tmpdir(), 'arist-dp2-' + Date.now() + '.txt');
    fs.writeFileSync(sp, 'select volume ' + esp + '\r\nremove letter=' + esp + '\r\nexit\r\n', 'latin1');
    await runCode('cmd', ['/c', 'diskpart /s "' + sp + '"']);
    fs.rmSync(sp, { force: true });
  } catch (e) { /* ignore */ }
}

async function installWin(opts, payloadDir, say) {
  const letters = freeLetters(2);
  if (letters.length < 2) throw new Error('Нет свободных букв дисков для разметки.');
  const esp = letters[0], data = letters[1];

  say(5, 'Размечаю флешку (загрузочный + данные)...');
  const pr = await partition(opts.device, esp, data);
  await new Promise((r) => setTimeout(r, 3500));
  const espRoot = esp + ':\\', dataRoot = data + ':\\';
  if (!fs.existsSync(espRoot) || !fs.existsSync(dataRoot)) {
    const tail = (pr.out || '').split(/\r?\n/).filter((l) => l.trim()).slice(-5).join(' | ');
    throw new Error('Разметка не удалась. ' + tail + ' — подробности в ' + pr.log + '. Закройте окна проводника с флешкой и повторите.');
  }

  say(25, 'Ставлю загрузчик GRUB на EFI-раздел...');
  const g = grubDir();
  if (!fs.existsSync(path.join(g, 'EFI'))) throw new Error('В сборке нет файлов загрузчика GRUB.');
  // Загрузчик, меню, тема, wimboot — всё на EFI-раздел (GRUB ищет конфиг там же).
  fs.cpSync(path.join(g, 'EFI'), path.join(espRoot, 'EFI'), { recursive: true });
  fs.cpSync(path.join(g, 'boot'), path.join(espRoot, 'boot'), { recursive: true });

  say(40, 'Копирую меню, тему и инструменты...');
  copyPayload(dataRoot, payloadDir, opts);

  let note = '';

  if (opts.linux) {
    say(48, 'Скачиваю образ Linux-среды (однократно, ~500–900 МБ)...');
    try {
      const isoDir = path.join(dataRoot, 'ISO');
      fs.mkdirSync(isoDir, { recursive: true });
      const dst = path.join(isoDir, 'Aristocrat_Linux.iso');
      await httpsDownload('https://github.com/WeiterTrade/aristocrat-usb/releases/download/linux-latest/Aristocrat_Linux.iso', dst);
      note += ' Linux-среда скачана.';
    } catch (e) {
      note += ' Linux-среду скачать не удалось (' + (e.message || e) + ') — образ ещё собирается в CI либо нет сети; положите .iso в папку ISO вручную.';
    }
  }
  if (opts.winpe) {
    say(55, 'Готовлю спасательную среду WinPE — при первом разе поставится ADK...');
    const mediaTmp = path.join(os.tmpdir(), 'arist-winpe-media-' + Date.now());
    const logFile = path.join(dataRoot, 'aristocrat-winpe-build.log');
    const r = await buildWinpeMedia(mediaTmp, logFile, say);
    if (r.built) {
      say(88, 'Размещаю спасательную среду на загрузочном разделе...');
      deployWinpeToEsp(espRoot, mediaTmp);
      try { fs.rmSync(mediaTmp, { recursive: true, force: true }); } catch (e) { /* ignore */ }
      note = ' Среда «Спасение» собрана.';
    } else {
      note = ' Среда НЕ собрана: ' + r.reason;
    }
  }

  say(95, 'Завершаю: имя, иконка, скрытие служебного...');
  await finalizeFlashWin(dataRoot, data, opts.label || 'ARISTOCRAT', esp);

  say(100, `Готово. Флешка собрана.` + note + ' Загрузитесь с неё (UEFI, Secure Boot выключить).');
}

// ------------------------------------------------------------------
async function install(opts, payloadDir, onProgress) {
  const say = (percent, text) => onProgress({ percent, text });
  if (process.platform === 'win32') return installWin(opts, payloadDir, say);
  throw new Error('Linux-установщик под новый загрузчик ещё в разработке. Используйте Windows.');
}

module.exports = { listDrives, install };
