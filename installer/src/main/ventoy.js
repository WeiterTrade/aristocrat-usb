// Логика установки: поиск флешек, скачивание Ventoy, установка, копирование payload.
// Кроссплатформенно: Windows и Linux.

const os = require('os');
const fs = require('fs');
const path = require('path');
const https = require('https');
const { execFile, spawn } = require('child_process');

function run(cmd, args, opts) {
  return new Promise((resolve, reject) => {
    execFile(cmd, args, Object.assign({ maxBuffer: 1024 * 1024 * 16 }, opts), (err, stdout, stderr) => {
      if (err) { err.stdout = stdout; err.stderr = stderr; return reject(err); }
      resolve(String(stdout));
    });
  });
}

function spawnWait(cmd, args) {
  return new Promise((resolve, reject) => {
    const p = spawn(cmd, args, { stdio: 'ignore' });
    p.on('error', reject);
    p.on('close', (code) => resolve(code));
  });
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
// Скачивание Ventoy
// ------------------------------------------------------------------
function httpsGet(url, headers) {
  return new Promise((resolve, reject) => {
    https.get(url, { headers: Object.assign({ 'User-Agent': 'aristocrat-usb' }, headers || {}) }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume();
        return resolve(httpsGet(res.headers.location, headers));
      }
      if (res.statusCode !== 200) { res.resume(); return reject(new Error('HTTP ' + res.statusCode)); }
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => resolve(Buffer.concat(chunks)));
    }).on('error', reject);
  });
}

function download(url, dest, headers, onProgress) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, { headers: Object.assign({ 'User-Agent': 'aristocrat-usb' }, headers || {}) }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume();
        return resolve(download(res.headers.location, dest, headers, onProgress));
      }
      if (res.statusCode !== 200) { res.resume(); return reject(new Error('HTTP ' + res.statusCode)); }
      const total = Number(res.headers['content-length'] || 0);
      let got = 0;
      const file = fs.createWriteStream(dest);
      res.on('data', (c) => { got += c.length; if (total && onProgress) onProgress(got / total); });
      res.pipe(file);
      file.on('finish', () => file.close(() => resolve(dest)));
      file.on('error', reject);
    });
    req.on('error', reject);
  });
}

async function latestVentoyAsset() {
  const body = await httpsGet('https://api.github.com/repos/ventoy/Ventoy/releases/latest');
  const rel = JSON.parse(body.toString('utf8'));
  const pat = process.platform === 'win32' ? /ventoy-.*-windows\.zip$/ : /ventoy-.*-linux\.tar\.gz$/;
  const asset = (rel.assets || []).find((a) => pat.test(a.name));
  if (!asset) throw new Error('Не нашёл подходящую сборку Ventoy.');
  return asset;
}

async function extract(archive, destDir) {
  if (process.platform === 'win32') {
    await run('powershell.exe', ['-NoProfile', '-Command',
      `Expand-Archive -Path "${archive}" -DestinationPath "${destDir}" -Force`]);
  } else {
    await run('tar', ['-xzf', archive, '-C', destDir]);
  }
}

function findFile(dir, name) {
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
// Копирование payload на флешку
// ------------------------------------------------------------------
function copyPayload(root, payloadDir, opts) {
  for (const e of fs.readdirSync(payloadDir, { withFileTypes: true })) {
    if (!opts.tools && (e.name === 'TOOLS')) continue;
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
  if (!out) throw new Error('Не нашёл раздел данных флешки. Скопируйте папку payload вручную.');
  return out.charAt(0) + ':\\';
}

async function linuxDataRoot(device) {
  const part = /[0-9]$/.test(device) ? `${device}p1` : `${device}1`;
  try { await run('udisksctl', ['mount', '-b', part]); } catch (e) { /* возможно уже смонтирован */ }
  const out = await run('lsblk', ['-J', '-o', 'NAME,MOUNTPOINT', part]);
  const tree = JSON.parse(out);
  const mp = tree.blockdevices && tree.blockdevices[0] && tree.blockdevices[0].mountpoint;
  if (!mp) throw new Error('Не удалось смонтировать раздел данных. Скопируйте payload вручную.');
  return mp;
}

// ------------------------------------------------------------------
// Установка
// ------------------------------------------------------------------
async function install(opts, payloadDir, onProgress) {
  const say = (percent, text) => onProgress({ percent, text });
  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'aristocrat-'));

  say(5, 'Ищу последнюю версию Ventoy...');
  const asset = await latestVentoyAsset();

  say(10, `Скачиваю Ventoy (${asset.name})...`);
  const archive = path.join(work, asset.name);
  await download(asset.browser_download_url, archive, null, (f) => say(10 + Math.round(f * 40), `Скачиваю Ventoy... ${Math.round(f * 100)}%`));

  say(52, 'Распаковываю Ventoy...');
  await extract(archive, work);

  if (process.platform === 'win32') {
    const exe = findFile(work, 'Ventoy2Disk.exe');
    if (!exe) throw new Error('Не нашёл Ventoy2Disk.exe.');
    say(60, 'Открылся установщик Ventoy — выберите флешку, нажмите Install и закройте окно.');
    await spawnWait(exe, []);
    say(80, 'Ищу раздел данных флешки...');
    await new Promise((r) => setTimeout(r, 2000));
    const root = await winDataRoot(opts.device, opts.label || 'ARISTOCRAT');
    say(88, 'Копирую меню, тему и инструменты...');
    copyPayload(root, payloadDir, opts);
    say(100, `Готово. Флешка собрана (${root}). Образы ОС кладите в папку ISO.`);
  } else {
    const sh = findFile(work, 'Ventoy2Disk.sh');
    if (!sh) throw new Error('Не нашёл Ventoy2Disk.sh.');
    say(60, 'Ставлю Ventoy (потребуется пароль администратора)...');
    const code = await spawnWait('pkexec', ['sh', sh, '-I', '-s', '-L', (opts.label || 'ARISTOCRAT'), opts.device]);
    if (code !== 0) throw new Error('Установка Ventoy отменена или не удалась.');
    say(80, 'Монтирую раздел данных...');
    await new Promise((r) => setTimeout(r, 1500));
    const root = await linuxDataRoot(opts.device);
    say(88, 'Копирую меню, тему и инструменты...');
    copyPayload(root, payloadDir, opts);
    say(100, `Готово. Флешка собрана (${root}). Образы ОС кладите в папку ISO.`);
  }

  try { fs.rmSync(work, { recursive: true, force: true }); } catch (e) { /* ignore */ }
}

module.exports = { listDrives, install };
