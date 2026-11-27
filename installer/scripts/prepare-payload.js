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

// .bat для консоли Windows — в CP866 + CRLF
function copyCp866(src, dst) {
  const text = fs.readFileSync(src, 'utf8').replace(/\r?\n/g, '\r\n');
  fs.writeFileSync(dst, iconv.encode(text, 'cp866'));
}
// Текстовые подсказки (.txt) — UTF-8 с BOM + CRLF, чтобы Блокнот читал без кракозябр
function writeTxt(dst, text) {
  fs.writeFileSync(dst, '﻿' + text.replace(/\r?\n/g, '\r\n'), 'utf8');
}
function copyTxt(src, dst) {
  writeTxt(dst, fs.readFileSync(src, 'utf8'));
}

rmrf(out);
mkdir(path.join(out, 'ISO'));
mkdir(path.join(out, 'RESCUE'));
mkdir(path.join(out, 'TOOLS', 'wizard'));

// Скрипт-реаниматор (CP866) и инструкция (UTF-8 для Блокнота)
copyCp866(path.join(root, 'rescue', 'scripts', 'reanimator.bat'), path.join(out, 'TOOLS', 'reanimator.bat'));
copyTxt(path.join(root, 'rescue', 'scripts', 'README.txt'), path.join(out, 'TOOLS', 'README.txt'));

// Мастер-экран
copy(path.join(root, 'rescue', 'wizard', 'wizard.hta'), path.join(out, 'TOOLS', 'wizard', 'wizard.hta'));

// Иконка флешки (для autorun.inf)
copy(path.join(__dirname, '..', 'build', 'icon.ico'), path.join(out, 'aristocrat.ico'));

// ASCII-метка раздела данных — по ней загрузчик GRUB находит флешку, чтобы
// подхватывать образы из папки ISO (буквы дисков в GRUB нет).
fs.writeFileSync(path.join(out, '.aristocrat-data'), 'Aristocrat USB data partition\r\n', 'latin1');

// Пометки в папках (UTF-8 с BOM)
writeTxt(path.join(out, 'ISO', 'положите_образы_сюда.txt'),
  'Сюда кладите образы ОС: WinPE, SystemRescue, Windows, Ubuntu.\r\nОни сами появятся в загрузочном меню.\r\n');
writeTxt(path.join(out, 'RESCUE', 'спасённые_файлы.txt'),
  'Сюда мастер сохраняет спасённые файлы.\r\n');

// Сборщик WinPE (для установщика на Windows): кладём рядом build-winpe.ps1 и startnet.cmd
rmrf(winpeOut);
mkdir(winpeOut);
copy(path.join(root, 'boot', 'winpe', 'build-winpe.ps1'), path.join(winpeOut, 'build-winpe.ps1'));
copy(path.join(root, 'boot', 'winpe', 'startnet.cmd'), path.join(winpeOut, 'startnet.cmd'));
// Мастер встраиваем в образ WinPE (он станет оболочкой — сразу полный экран, без cmd)
copy(path.join(root, 'rescue', 'wizard', 'wizard.hta'), path.join(winpeOut, 'wizard.hta'));

console.log('payload собран в', out);
console.log('winpe-сборщик собран в', winpeOut);
