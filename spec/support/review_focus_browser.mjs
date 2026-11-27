import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { copyFile, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { setTimeout as pause } from 'node:timers/promises';

const [htmlPath, plainPath, screenshotPath] = process.argv.slice(2);
const working = await mkdtemp(join(tmpdir(), 'review-focus-'));
const executable = process.env.CW_CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const chrome = spawn(executable, ['--headless', '--no-first-run', '--disable-background-networking',
  '--remote-debugging-port=0', '--user-data-dir=' + working, 'about:blank'], { stdio: 'ignore' });
let socket;

async function waitFor(condition) {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    try {
      if (await condition()) return;
    } catch (error) {
      if (attempt === 99) throw error;
    }
    await pause(50);
  }
  throw Error('Timed out waiting for browser state');
}

try {
  let port;
  await waitFor(async () => {
    port = (await readFile(join(working, 'DevToolsActivePort'), 'utf8')).split('\n')[0];
    return Boolean(port);
  });
  const tabs = await (await fetch('http://127.0.0.1:' + port + '/json/list')).json();
  socket = new WebSocket(tabs.find(tab => tab.type === 'page').webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    socket.addEventListener('open', resolve, { once: true });
    socket.addEventListener('error', reject, { once: true });
  });

  let lastId = 0;
  const pending = new Map();
  const network = [];
  socket.addEventListener('message', ({ data }) => {
    const message = JSON.parse(data);
    if (message.method === 'Network.requestWillBeSent') network.push(message.params.request.url);
    if (!pending.has(message.id)) return;
    const { resolve, reject } = pending.get(message.id);
    pending.delete(message.id);
    if (message.error) reject(Error(JSON.stringify(message.error)));
    else resolve(message.result);
  });

  function send(method, params = {}) {
    return new Promise((resolve, reject) => {
      const id = ++lastId;
      pending.set(id, { resolve, reject });
      socket.send(JSON.stringify({ id, method, params }));
    });
  }

  async function evaluate(expression) {
    const result = await send('Runtime.evaluate', { expression, returnByValue: true });
    if (result.exceptionDetails) throw Error(JSON.stringify(result.exceptionDetails));
    return result.result.value;
  }

  async function openFile(path, expectedSelector) {
    const url = pathToFileURL(path).href;
    await send('Page.navigate', { url });
    await waitFor(() => evaluate('location.href === ' + JSON.stringify(url) +
      ' && document.readyState === "complete" && !!document.querySelector(' + JSON.stringify(expectedSelector) + ')'));
  }

  function key(key, virtualKeyCode) {
    const code = key === ' ' ? 'Space' : key;
    const text = key === 'Enter' ? '\r' : undefined;
    return send('Input.dispatchKeyEvent', { type: 'keyDown', key, code, text, windowsVirtualKeyCode: virtualKeyCode })
      .then(() => send('Input.dispatchKeyEvent', { type: 'keyUp', key, code, windowsVirtualKeyCode: virtualKeyCode }));
  }

  async function click(selector) {
    const point = await evaluate('(() => { const r=document.querySelector(' + JSON.stringify(selector) +
      ').getBoundingClientRect(); return {x:r.x+r.width/2,y:r.y+r.height/2}; })()');
    await send('Input.dispatchMouseEvent', { type: 'mousePressed', ...point, button: 'left', clickCount: 1 });
    await send('Input.dispatchMouseEvent', { type: 'mouseReleased', ...point, button: 'left', clickCount: 1 });
  }

  function choose(value) {
    return evaluate('(() => { const select=document.querySelector("#focus-level"); select.value=' + JSON.stringify(value) +
      '; select.dispatchEvent(new Event("change", {bubbles:true})); })()');
  }

  const codeText = 'Array.from(document.querySelectorAll("article pre > code"), code => code.textContent)';
  const first = '#BLOCK-001 .focus-trigger';
  const third = '#BLOCK-003 .focus-trigger';
  const scroll = 'JSON.stringify([scrollX, scrollY])';

  await send('Page.enable');
  await send('Network.enable');
  await send('Network.emulateNetworkConditions', { offline: true, latency: 0, downloadThroughput: 0, uploadThroughput: 0 });
  await send('Emulation.setDeviceMetricsOverride', { width: 1280, height: 900, deviceScaleFactor: 1, mobile: false });

  await openFile(plainPath, 'article pre');
  const original = await evaluate(codeText);
  assert.equal(await evaluate('document.scripts.length'), 0);
  await openFile(htmlPath, first);
  assert.equal(await evaluate('navigator.onLine'), false);
  assert.equal(await evaluate('document.querySelectorAll("nav button, nav select").length'), 0);
  assert.deepEqual(await evaluate(codeText), original);
  await evaluate('document.querySelector(' + JSON.stringify(first) + ').scrollIntoView({block:"center"}); true');
  const before = await evaluate(scroll);
  await click(first);
  assert.equal(await evaluate('document.activeElement.id'), 'focus-level');
  assert.equal(await evaluate(scroll), before);
  assert.equal(await evaluate('document.querySelector("#focus-panel").closest("pre") === null'), true);
  const content = await evaluate('document.querySelector("#focus-panel").innerText');
  assert.match(content, /BLOCK-001/);
  assert.match(content, /architecture_boundary/);
  assert.match(content, /Who owns the retry/);
  assert.match(content, /Which record wins/);
  assert.match(content, /Line [0-9]+/);
  assert.deepEqual(await evaluate('Array.from(document.querySelector("#focus-level").options, o=>o.value)'),
    ['', 'agent_managed', 'summary', 'walkthrough']);

  await choose('walkthrough');
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), 'walkthrough');
  await choose('agent_managed');
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), 'agent_managed');
  await choose('');
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), '');
  await choose('summary');
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), 'summary');
  assert.equal(await evaluate('document.activeElement.id'), 'focus-level');
  assert.equal(await evaluate(scroll), before);
  assert.match(await evaluate('document.querySelector("#focus-panel").innerText'), /Recommendation.*Walkthrough/);
  if (screenshotPath) {
    const { data } = await send('Page.captureScreenshot', { format: 'png' });
    await writeFile(screenshotPath, Buffer.from(data, 'base64'));
  }
  await key('Escape', 27);
  assert.equal(await evaluate('document.activeElement.matches(' + JSON.stringify(first) + ')'), true);
  assert.equal(await evaluate(scroll), before);
  await key(' ', 32);
  assert.equal(await evaluate('document.activeElement.id'), 'focus-level');
  await click('#focus-close');
  assert.equal(await evaluate('document.activeElement.matches(' + JSON.stringify(first) + ')'), true);
  assert.equal(await evaluate(scroll), before);
  console.log('PASS: offline, continuous code, mouse and keyboard, same-position focus restoration, complete B3 evidence.');

  await evaluate('window.beforeFocusReload = true');
  await send('Page.reload');
  await waitFor(() => evaluate('document.readyState === "complete" && !window.beforeFocusReload && !!document.querySelector(".focus-trigger")'));
  await evaluate('document.querySelector(' + JSON.stringify(first) + ').focus()');
  await key('Enter', 13);
  assert.equal(await evaluate('document.activeElement.id'), 'focus-level');
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), 'summary');
  await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 1, mobile: true });
  const moved = join(working, 'moved.html');
  await copyFile(htmlPath, moved);
  await openFile(moved, third);
  await evaluate('document.querySelector(' + JSON.stringify(third) + ').focus()');
  await key('Enter', 13);
  assert.match(await evaluate('document.querySelector("#focus-panel").innerText'), /Pending/);
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), '');
  assert(await evaluate('(() => { const r=document.querySelector("#focus-panel").getBoundingClientRect(); return r.top >= 0 && r.bottom <= innerHeight && r.left >= 0 && r.right <= innerWidth; })()'));
  await key('Escape', 27);
  await evaluate('document.querySelector(' + JSON.stringify(first) + ').focus()');
  await key('Enter', 13);
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), '');
  console.log('PASS: same-file reload restores override; relocated copy starts at Policy Default; narrow viewport fits.');

  const denied = await send('Page.addScriptToEvaluateOnNewDocument', {
    source: 'Object.defineProperty(window, "localStorage", {get() {throw new DOMException("denied", "SecurityError");}});'
  });
  await openFile(htmlPath, first);
  await evaluate('document.querySelector(' + JSON.stringify(first) + ').focus()');
  await key('Enter', 13);
  await choose('agent_managed');
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), 'agent_managed');
  assert.match(await evaluate('document.querySelector("#focus-storage-status").textContent'), /only in this open page/i);
  await send('Page.removeScriptToEvaluateOnNewDocument', { identifier: denied.identifier });
  await send('Page.addScriptToEvaluateOnNewDocument', {
    source: 'Storage.prototype.setItem = () => { throw new DOMException("full", "QuotaExceededError"); };'
  });
  await openFile(moved, first);
  await evaluate('document.querySelector(' + JSON.stringify(first) + ').focus()');
  await key('Enter', 13);
  await choose('walkthrough');
  assert.equal(await evaluate('document.querySelector("#focus-level").value'), 'walkthrough');
  assert.equal(await evaluate('document.querySelector("#focus-storage-status").hidden'), false);
  assert.equal(network.filter(url => /^https?:/.test(url)).length, 0);
  console.log('PASS: denied storage retains editable page state, shows a status, and makes no external requests.');
} finally {
  socket?.close();
  if (chrome.exitCode === null) {
    const finished = new Promise(resolve => chrome.once('close', resolve));
    chrome.kill();
    await finished;
  }
  await rm(working, { recursive: true, force: true });
}
