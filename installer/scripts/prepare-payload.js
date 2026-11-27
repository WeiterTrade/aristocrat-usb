// Собирает resources/payload — то, что установщик копирует на флешку.
// Берёт меню, тему и спасательные инструменты из репозитория, скрипт-реаниматор
// переводит в CP866 с CRLF (для консоли Windows). Кроссплатформенно.

const fs = require('fs');
const path = require('path');
const iconv = require('iconv-lite');

const root = path.join(__dirname, '..', '..');          // корень репозитория
const out = path.join(__dirname, '..', 'resources', 'payload');
const winpeOut = path.join(__dirname, '..', 'resources', 'winpe');

function rmrf(p) { fs.rmSync(p, { recursive: true, force: true }); }
function mkdir(p) { fs.mkdirSync(p, { recursive: true }); }
function copy(src, dst) { fs.cpSync(src, dst, { recursive: true }); }

function copyCp866(src, dst) {
  const text = fs.readFileSync(src, 'utf8').replace(/\r?\n/g, '\r\n');
  fs.writeFileSync(dst, iconv.encode(text, 'cp866'));
}

rmrf(out);
mkdir(path.join(out, 'ventoy'));
mkdir(path.join(out, 'ISO'));
mkdir(path.join(out, 'RESCUE'));
mkdir(path.join(out, 'TOOLS', 'wizard'));

// Меню и тема Ventoy
copy(path.join(root, 'boot', 'ventoy', 'ventoy.json'), path.join(out, 'ventoy', 'ventoy.json'));
copy(path.join(root, 'boot', 'ventoy', 'theme'), path.join(out, 'ventoy', 'theme'));

// Скрипт-реаниматор и инструкция (CP866 + CRLF)
copyCp866(path.join(root, 'rescue', 'scripts', 'reanimator.bat'), path.join(out, 'TOOLS', 'reanimator.bat'));
copyCp866(path.join(root, 'rescue', 'scripts', 'README.txt'), path.join(out, 'TOOLS', 'README.txt'));

// Мастер-экран
copy(path.join(root, 'rescue', 'wizard', 'wizard.hta'), path.join(out, 'TOOLS', 'wizard', 'wizard.hta'));

// WinPE-автозапуск (для справки/сборки среды)
mkdir(path.join(out, '_winpe'));
copy(path.join(root, 'boot', 'winpe', 'startnet.cmd'), path.join(out, '_winpe', 'startnet.cmd'));

// Пометки в пустых папках
fs.writeFileSync(path.join(out, 'ISO', 'положите_образы_сюда.txt'),
  iconv.encode('Сюда кладите образы ОС: WinPE, SystemRescue, Windows, Ubuntu.\r\n', 'cp866'));
fs.writeFileSync(path.join(out, 'RESCUE', 'спасённые_файлы.txt'),
  iconv.encode('Сюда мастер сохраняет спасённые файлы.\r\n', 'cp866'));

// Сборщик WinPE (для установщика на Windows): кладём рядом build-winpe.ps1 и startnet.cmd
rmrf(winpeOut);
mkdir(winpeOut);
copy(path.join(root, 'boot', 'winpe', 'build-winpe.ps1'), path.join(winpeOut, 'build-winpe.ps1'));
copy(path.join(root, 'boot', 'winpe', 'startnet.cmd'), path.join(winpeOut, 'startnet.cmd'));

console.log('payload собран в', out);
console.log('winpe-сборщик собран в', winpeOut);
