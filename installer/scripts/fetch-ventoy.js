// Скачивает Ventoy под текущую ОС и распаковывает в resources/ventoy,
// чтобы electron-builder вшил его в приложение. Запускается при сборке.

const fs = require('fs');
const os = require('os');
const path = require('path');
const https = require('https');
const { execFileSync } = require('child_process');

const outDir = path.join(__dirname, '..', 'resources', 'ventoy');

function httpsGet(url, headers) {
  return new Promise((resolve, reject) => {
    https.get(url, { headers: Object.assign({ 'User-Agent': 'aristocrat-usb' }, headers || {}) }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume(); return resolve(httpsGet(res.headers.location, headers));
      }
      if (res.statusCode !== 200) { res.resume(); return reject(new Error('HTTP ' + res.statusCode + ' ' + url)); }
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => resolve(Buffer.concat(chunks)));
    }).on('error', reject);
  });
}

function download(url, dest, headers) {
  return new Promise((resolve, reject) => {
    https.get(url, { headers: Object.assign({ 'User-Agent': 'aristocrat-usb' }, headers || {}) }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume(); return resolve(download(res.headers.location, dest, headers));
      }
      if (res.statusCode !== 200) { res.resume(); return reject(new Error('HTTP ' + res.statusCode)); }
      const file = fs.createWriteStream(dest);
      res.pipe(file);
      file.on('finish', () => file.close(() => resolve(dest)));
      file.on('error', reject);
    }).on('error', reject);
  });
}

async function main() {
  const isWin = process.platform === 'win32';
  const pat = isWin ? /ventoy-.*-windows\.zip$/ : /ventoy-.*-linux\.tar\.gz$/;

  const apiHeaders = process.env.GITHUB_TOKEN ? { Authorization: 'Bearer ' + process.env.GITHUB_TOKEN } : {};
  const body = await httpsGet('https://api.github.com/repos/ventoy/Ventoy/releases/latest', apiHeaders);
  const rel = JSON.parse(body.toString('utf8'));
  const asset = (rel.assets || []).find((a) => pat.test(a.name));
  if (!asset) throw new Error('Не нашёл подходящую сборку Ventoy.');

  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'ventoy-'));
  const archive = path.join(work, asset.name);
  console.log('Скачиваю', asset.name);
  await download(asset.browser_download_url, archive);

  console.log('Распаковываю...');
  if (isWin) {
    execFileSync('powershell.exe', ['-NoProfile', '-Command',
      `Expand-Archive -Path "${archive}" -DestinationPath "${work}" -Force`], { stdio: 'inherit' });
  } else {
    execFileSync('tar', ['-xzf', archive, '-C', work], { stdio: 'inherit' });
  }

  const inner = fs.readdirSync(work, { withFileTypes: true })
    .filter((e) => e.isDirectory() && /^ventoy-/.test(e.name))
    .map((e) => path.join(work, e.name))[0];
  if (!inner) throw new Error('Не нашёл распакованную папку Ventoy.');

  fs.rmSync(outDir, { recursive: true, force: true });
  fs.mkdirSync(outDir, { recursive: true });
  fs.cpSync(inner, outDir, { recursive: true });
  fs.rmSync(work, { recursive: true, force: true });
  console.log('Ventoy готов в', outDir);
}

main().catch((e) => { console.error(e.message || e); process.exit(1); });
