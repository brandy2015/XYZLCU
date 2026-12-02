// A local-only two-window Electron app. The harness observes DOM state independently of AX.
const { app, BrowserWindow } = require('electron');
const fs = require('node:fs');
const path = require('node:path');
const work = process.env.XYZLCU_ELECTRON_FIXTURE;
const nonce = process.env.XYZLCU_ELECTRON_NONCE;
if (!work || !/^[0-9a-f]{32}$/.test(nonce || '')) throw Error('Run with electron_focus_test.py');
app.setPath('userData', path.join(work, 'profile'));
app.setPath('logs', path.join(work, 'logs'));
app.setActivationPolicy('accessory');
const windows = [];
let quitting = false;
app.on('before-quit', () => { quitting = true; });
app.whenReady().then(async () => {
  for (const label of ['A', 'B']) {
    const title = `XYZLCU ${nonce} ${label}`;
    const html = `<!doctype html><meta charset="utf-8"><title>${title}</title>
      <label>Review field <input id="review" aria-label="Review field"></label>
      <a id="save" href="#" aria-label="Save draft"><img alt="Save icon" width="20" height="20" src="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='20' height='20'%3E%3Crect width='20' height='20' fill='blue'/%3E%3C/svg%3E"><span>Save draft</span></a>
      <output id="saved"></output>
      <label>Inline note <textarea id="note" aria-label="Inline note">A🌍XX尾</textarea></label>
      <button id="selectNote">Select note text</button>
      <div id="region" role="region" aria-label="Nested notes" tabindex="0" style="height:100px;overflow:auto">
        <div style="height:1400px"></div><button id="last">Last note</button></div>
      <script>save.addEventListener('click', event => {event.preventDefault(); saved.textContent = review.value;});
        selectNote.addEventListener('click', () => {note.focus(); note.setSelectionRange(3, 5);});</script>`;
    const file = path.join(work, label + '.html');
    fs.writeFileSync(file, html);
    const win = new BrowserWindow({ width: 420, height: 320, show: false,
      webPreferences: { sandbox: true, nodeIntegration: false, contextIsolation: true, backgroundThrottling: false }});
    windows.push(win);
    await win.loadFile(file);
    win.showInactive();
  }
  let sample = 0;
  async function observe() {
    const samples = await Promise.all(windows.map(win => win.webContents.executeJavaScript(`(() => {
      const field = document.querySelector('#review'), region = document.querySelector('#region');
      const last = document.querySelector('#last').getBoundingClientRect(), view = region.getBoundingClientRect();
      const note = document.querySelector('#note');
      return {field:field.value, saved:document.querySelector('#saved').textContent, top:region.scrollTop,
        note:note.value, selection:[note.selectionStart, note.selectionEnd], noteFocused:document.activeElement === note,
        visible:last.top >= view.top && last.bottom <= view.bottom}; })()`)));
    const report = { pid: process.pid, version: process.versions.electron, sample: ++sample, windows: samples };
    fs.writeFileSync(path.join(work, 'next.json'), JSON.stringify(report));
    fs.renameSync(path.join(work, 'next.json'), path.join(work, 'observed.json'));
    if (!quitting) setTimeout(() => observe().catch(error => {
      if (!quitting && !windows.some(win => win.isDestroyed())) { console.error(error); app.exit(1); }
    }), 80);
  }
  await observe();
}).catch(error => { console.error(error); app.exit(1); });
