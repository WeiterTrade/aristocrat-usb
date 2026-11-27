const $ = (id) => document.getElementById(id);

$('min').addEventListener('click', () => window.api.minimize());
$('close').addEventListener('click', () => window.api.close());

const drives = $('drives');
const statusEl = $('status');
const bar = $('bar');
const installBtn = $('install');
const refreshBtn = $('refresh');

function setStatus(text, percent) {
  statusEl.textContent = text;
  if (typeof percent === 'number') bar.style.width = percent + '%';
}

async function loadDrives() {
  drives.innerHTML = '';
  setStatus('Ищу флешки...');
  let list = [];
  try { list = await window.api.listDrives(); } catch (e) { list = []; }
  if (!list.length) {
    const o = document.createElement('option');
    o.value = '';
    o.textContent = 'USB-флешки не найдены — вставьте и нажмите Обновить';
    drives.appendChild(o);
  } else {
    for (const d of list) {
      const o = document.createElement('option');
      o.value = d.device;
      o.textContent = d.display;
      drives.appendChild(o);
    }
  }
  setStatus('Готов к установке.');
}

window.api.onProgress((p) => setStatus(p.text, p.percent));

refreshBtn.addEventListener('click', loadDrives);

installBtn.addEventListener('click', async () => {
  const device = drives.value;
  if (!device) { alert('Сначала выберите флешку.'); return; }
  const name = ($('label').value || 'ARISTOCRAT').trim().toUpperCase().slice(0, 11);
  if (!confirm('Все данные на выбранной флешке будут стёрты. Продолжить?')) return;

  installBtn.disabled = true;
  refreshBtn.disabled = true;
  try {
    const res = await window.api.install({
      device: device,
      label: name,
      winpe: $('optWinpe').checked,
      linux: $('optLinux').checked,
      tools: $('optTools').checked
    });
    if (res && res.ok) {
      alert('Готово! Флешка собрана. Образы ОС кладите в папку ISO на флешке.');
    } else {
      setStatus('Ошибка: ' + (res && res.error ? res.error : 'неизвестно'), 0);
      alert('Ошибка: ' + (res && res.error ? res.error : 'неизвестно'));
    }
  } finally {
    installBtn.disabled = false;
    refreshBtn.disabled = false;
  }
});

loadDrives();
