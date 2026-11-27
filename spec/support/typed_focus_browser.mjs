import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { setTimeout as pause } from 'node:timers/promises';

const [html, stress, draft = new URL('../fixtures/typed_review_focus/checked_review.md', import.meta.url), screenshot] =
  process.argv.slice(2);
const profile = await mkdtemp(join(tmpdir(), 'cw-review-prototype-'));
const executable = process.env.CW_CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const chrome = spawn(executable, [
  '--headless', '--disable-background-networking', '--no-first-run',
  '--remote-debugging-port=0', '--user-data-dir=' + profile, 'about:blank'
], { stdio: 'ignore' });
let socket;
async function wait(predicate) {
  for (let n = 0; n < 120; n++) {
    try { const value = await predicate(); if (value) return value; } catch (error) { if (n === 119) throw error; }
    await pause(30);
  }
  throw Error('Browser was not ready');
}
try {
  const port = await wait(async () => (await readFile(join(profile, 'DevToolsActivePort'), 'utf8')).split('\n')[0]);
  const [page] = await (await fetch('http://127.0.0.1:' + port + '/json/list')).json();
  socket = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    socket.addEventListener('open', resolve, { once: true });
    socket.addEventListener('error', reject, { once: true });
  });
  const network = [];
  const calls = new Map();
  let id = 0;
  socket.addEventListener('message', ({data}) => {
    const m = JSON.parse(data);
    if (m.method === 'Network.requestWillBeSent') network.push(m.params.request.url);
    const call = calls.get(m.id);
    if (!call) return;
    calls.delete(m.id);
    if (m.error) call.reject(Error(m.error.message));
    else call.resolve(m.result);
  });
  function cdp(method, params={}) {
    const request = {id: ++id, method, params};
    return new Promise((resolve, reject) => {
      calls.set(id, {resolve, reject});
      socket.send(JSON.stringify(request));
    });
  }
  async function js(expression) {
    const result = await cdp('Runtime.evaluate', {expression, returnByValue: true});
    if (result.exceptionDetails) throw Error(JSON.stringify(result.exceptionDetails));
    return result.result.value;
  }
  await cdp('Page.enable');

  await cdp('Network.enable');
  await cdp('Network.emulateNetworkConditions', { offline: true, latency: 0, downloadThroughput: 0, uploadThroughput: 0 });

  async function viewport(width, height) {
    await cdp('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: width < 600 });
  }

  async function open(path) {
    const href = pathToFileURL(path).href;
    await cdp('Page.navigate', { url: href });
    await wait(() => js('document.readyState === "complete" && location.href === ' + JSON.stringify(href) +
      ' && !!document.querySelector("#focus-BLOCK-003")'));
    assert.equal(await js('navigator.onLine'), false);
  }

  async function alignment(zoom = 1) {
    const bounds = await js(`Array.from(document.querySelectorAll(".block-marker"), marker => {
      const source = marker.closest("pre").getBoundingClientRect();
      const label = marker.getBoundingClientRect();
      const control = document.getElementById("focus-" + marker.id).getBoundingClientRect();
      return {
        id: marker.id, width: control.width, gap: control.left - source.right,
        delta: Math.abs((label.top + label.bottom - control.top - control.bottom) / 2)
      };
    })`);
    for (const bound of bounds) {
      assert.equal(bound.width, 124 * zoom, JSON.stringify(bound));
      assert(bound.gap > 5 && bound.delta <= 4 * zoom, JSON.stringify(bound));
    }
    return bounds.length;
  }

  async function choose(target, level) {
    await js('(() => { const select=document.getElementById("focus-" + ' + JSON.stringify(target) +
      '); select.focus({preventScroll:true}); select.value=' + JSON.stringify(level) +
      '; select.dispatchEvent(new Event("change",{bubbles:true})); })()');
  }

  async function click(selector) {
    const point = await js('(() => { const r=document.querySelector(' + JSON.stringify(selector) +
      ').getBoundingClientRect(); return {x:r.x + r.width/2,y:r.y + r.height/2}; })()');
    await cdp('Input.dispatchMouseEvent', { type: 'mousePressed', ...point, button: 'left', clickCount: 1 });
    await cdp('Input.dispatchMouseEvent', { type: 'mouseReleased', ...point, button: 'left', clickCount: 1 });
  }

  const original = await readFile(draft, 'utf8');
  const exact = [...original.matchAll(/^\x60{3}text\n([\s\S]*?)\n^\x60{3}$/gm)].map(match => match[1]);
  const text = 'Array.from(document.querySelectorAll(".focus-source code"), code => code.textContent)';
  const record = 'JSON.parse(localStorage.getItem("comprehension-workflow:typed-focus:" + document.body.dataset.focusIdentity))';
  const firstQuestion = 'Which source should be used if the workspace changes during the check?';
  const secondQuestion = 'Who updates an evidence reference after a file moves?';

  await viewport(1440, 980);
  await open(html);
  assert.deepEqual(await js(text), exact);
  assert.equal(await alignment(), 4);
  assert.equal(await js('document.querySelectorAll(".focus-rationale select").length'), 3);
  assert.equal(await js('document.querySelector("#focus-RATIONALE-003").value'), 'summary');
  assert.equal(await js('document.querySelector("#focus-BLOCK-002").value'), '');
  assert.equal(await js('document.querySelector("#focus-BLOCK-003").value'), 'walkthrough');
  assert.equal(await js('document.querySelector(".integrity").open'), false);

  await js('document.getElementById("RATIONALE-003").scrollIntoView({block:"center"})');
  const before = await js('document.querySelector(".reader").scrollTop');
  await click('[data-evidence-for=RATIONALE-003]');
  const details = await js('document.querySelector("#focus-evidence-content").innerText');
  assert.match(details, /Partial coverage/);
  assert.match(details, /BLOCK-001[\s\S]*Summary[\s\S]*BLOCK-002[\s\S]*Unselected/);
  assert(details.includes(firstQuestion) && details.includes(secondQuestion));
  assert.equal(await js('document.querySelector(".reader").scrollTop'), before);
  assert.equal(await js('document.querySelector(".reader").getBoundingClientRect().bottom <= document.querySelector("#focus-evidence").getBoundingClientRect().top'), true);

  await choose('RATIONALE-003', 'agent_managed');
  assert.equal(await js('document.querySelector("#focus-RATIONALE-003").selectedOptions[0].textContent'), 'None');
  assert.equal(await js('document.querySelector("#focus-BLOCK-002").value'), '');
  assert.equal(await js('document.querySelector("#focus-evidence-content").innerText'), details);
  await cdp('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Escape', code: 'Escape', windowsVirtualKeyCode: 27 });
  await cdp('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Escape', code: 'Escape', windowsVirtualKeyCode: 27 });
  assert.equal(await js('document.activeElement.dataset.evidenceFor'), 'RATIONALE-003');
  await choose('BLOCK-002', 'agent_managed');
  assert.equal(await js('document.querySelector("#focus-BLOCK-002").selectedOptions[0].textContent'), 'None');

  await viewport(390, 844);
  await open(stress);
  assert.equal(await alignment(), 28);
  assert(await js('document.documentElement.scrollWidth <= innerWidth'));
  await js('document.getElementById("BLOCK-005").scrollIntoView({block:"center"})');
  const result = await js(`(() => {
    const a = document.getElementById("focus-BLOCK-005");
    const b = document.getElementById("focus-BLOCK-006");
    const source = document.getElementById("BLOCK-005").closest("pre");
    const x = a.getBoundingClientRect().left;
    source.scrollLeft = 600;
    const bounds = a.getBoundingClientRect();
    return {gap: b.getBoundingClientRect().top - bounds.bottom, scrolled: source.scrollLeft === 600,
      fixed: x === bounds.left, hit: document.elementFromPoint(bounds.left + 20, bounds.top + 10) === a};
  })()`);
  assert.deepEqual(result, { gap: 29, scrolled: true, fixed: true, hit: true });
  await js('document.documentElement.style.zoom="1.25"; document.documentElement.style.setProperty("--mono", "Courier New, monospace")');
  assert.equal(await alignment(1.25), 28);
  assert.equal(await js('document.querySelector(".focus-source").style.whiteSpace || getComputedStyle(document.querySelector(".focus-source")).whiteSpace'), 'pre');

  await viewport(1440, 980);
  await open(html);
  assert.equal(await js('document.querySelector("#focus-RATIONALE-003").value'), 'agent_managed');
  assert.equal(await js('document.querySelector("#focus-BLOCK-002").value'), 'agent_managed');
  await choose('RATIONALE-003', 'summary');
  assert.equal(await js(record + '.overrides.some(o => o.target_id === "RATIONALE-003")'), false);
  await choose('BLOCK-002', '');
  assert.equal(await js(record + '.overrides.length'), 0);

  await js(`(() => {
    const identity = JSON.parse(document.body.dataset.focusIdentity);
    identity.basis_sha256 = "0".repeat(64);
    const old = JSON.stringify(identity);
    localStorage.setItem("comprehension-workflow:typed-focus:" + old, JSON.stringify({
      identity: old, overrides:[{target_type:"logical_block",target_id:"BLOCK-003",level:"agent_managed"}]
    }));
  })()`);
  await open(stress);
  await open(html);
  assert.equal(await js('document.querySelector("#focus-BLOCK-003").value'), 'walkthrough');
  await choose('BLOCK-003', 'summary');
  assert.equal(await js('Object.keys(localStorage).filter(k => k.includes("0".repeat(64))).length'), 1);

  if (screenshot) {
    await js('document.getElementById("BLOCK-003").scrollIntoView({block:"center"})');
    const image = await cdp('Page.captureScreenshot', { format: 'png' });
    await writeFile(screenshot, Buffer.from(image.data, 'base64'));
  }

  await cdp('Page.addScriptToEvaluateOnNewDocument', {
    source: 'Object.defineProperty(window, "localStorage", {get() {throw new DOMException("denied", "SecurityError");}});'
  });
  await open(stress);
  await choose('BLOCK-003', 'summary');
  assert.equal(await js('document.querySelector("#focus-BLOCK-003").value'), 'summary');
  assert.match(await js('document.querySelector("#focus-storage-status").innerText'), /only on this open page/);
  assert.equal(network.some(url => /^https?:/.test(url)), false);
  console.log('PASS: real offline production review, exact source, partial evidence and unchanged questions, typed independent overrides, persistence, stale isolation, storage denial, narrow overflow, zoom, alternate font and crowded method.');
} finally {
  socket?.close();
  if (chrome.exitCode === null) {
    const closed = new Promise(resolve => chrome.once('close', resolve));
    chrome.kill();
    await closed;
  }
  await rm(profile, { recursive: true, force: true });
}
