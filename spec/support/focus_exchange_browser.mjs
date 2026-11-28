import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { setTimeout as pause } from 'node:timers/promises';

const output = await mkdtemp(join(process.argv[2] || tmpdir(), 'slugifier-review-'));
const cli = fileURLToPath(new URL('../../bin/comprehension-artifacts', import.meta.url));
const fixture = fileURLToPath(new URL('../fixtures/slugifier_review/', import.meta.url));
const assessments = await readFile(join(fixture, 'assessments.json'), 'utf8');
const { design } = JSON.parse(assessments);
const ruby = process.env.CW_RUBY || 'ruby';
const chrome = process.env.CW_CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const opener = join(output, process.platform === 'darwin' ? 'open' : 'xdg-open');

await writeFile(opener, '#!/bin/sh\n' +
  'printf "%s\\n" "$1" > "$CW_PROFILE/opened-url"\n' +
  '"$CW_TEST_CHROME" --headless --no-first-run --disable-background-networking --remote-debugging-port=0 ' +
  '--user-data-dir="$CW_PROFILE" "$1" </dev/null >"$CW_PROFILE/chrome.log" 2>&1 &\n' +
  'printf "%s\\n" "$!" > "$CW_PROFILE/chrome-pid"\n', { mode: 0o700 });

function command(project, ...args) {
  return [cli, '--project', project, '--slice', design.slice_id, ...args];
}

function run(project, args, input) {
  const result = spawnSync(ruby, command(project, ...args), { encoding: 'utf8', input });
  assert.equal(result.status, 0, result.stderr || result.stdout);
  return result.stdout;
}

async function wait(predicate) {
  for (let n = 0; n < 300; n++) {
    const value = await predicate();
    if (value) return value;
    await pause(30);
  }
  throw Error('Timed out waiting for review');
}

async function setup(name) {
  const project = join(output, name);
  await mkdir(project);
  run(project, ['create'], JSON.stringify({
    slice_id: design.slice_id, title: 'Slugifier', goal: 'Normalize input',
    scope: 'One-shot browser review test', created_at: new Date().toISOString()
  }));
  run(project, ['draft', design.version, join(fixture, 'draft.md')]);
  run(project, ['review', design.version]);
  const preview = run(project, ['prepare-focus-review', design.version, design.sha256, '-'], assessments);
  assert(!preview.includes('id="submit-review"'));
  return project;
}

async function browser(profile) {
  const port = await wait(async () => {
    const active = await readFile(join(profile, 'DevToolsActivePort'), 'utf8').catch(() => '');
    return active.split('\n')[0];
  });
  const pages = await (await fetch('http://127.0.0.1:' + port + '/json/list')).json();
  const ws = new WebSocket(pages.find(page => page.type === 'page').webSocketDebuggerUrl);
  await once(ws, 'open');
  const calls = new Map();
  let id = 0;
  ws.addEventListener('message', ({ data }) => {
    const message = JSON.parse(data);
    const call = calls.get(message.id);
    if (!call) return;
    calls.delete(message.id);
    if (message.error) call.reject(Error(message.error.message));
    else call.resolve(message.result);
  });
  const cdp = (method, params = {}) => new Promise((resolve, reject) => {
    calls.set(++id, { resolve, reject });
    ws.send(JSON.stringify({ id, method, params }));
  });
  const js = async expression => {
    const result = await cdp('Runtime.evaluate', { expression, returnByValue: true });
    if (result.exceptionDetails) throw Error(JSON.stringify(result.exceptionDetails));
    return result.result.value;
  };
  const click = async selector => {
    const point = await js(`(() => {
      const element = document.querySelector(${JSON.stringify(selector)});
      element.scrollIntoView({block:'center'});
      const rect = element.getBoundingClientRect();
      return {x:rect.left + rect.width / 2, y:rect.top + rect.height / 2};
    })()`);
    await cdp('Input.dispatchMouseEvent', { type: 'mousePressed', ...point, button: 'left', clickCount: 1 });
    await cdp('Input.dispatchMouseEvent', { type: 'mouseReleased', ...point, button: 'left', clickCount: 1 });
  };
  return { ws, js, click };
}

async function session(project, name, exercise) {
  const profile = await mkdtemp(join(output, name + '-chrome-'));
  const server = spawn(ruby, command(project, 'serve-review', design.version, design.sha256, '--open'), {
    env: { ...process.env, PATH: output + ':' + process.env.PATH, CW_PROFILE: profile, CW_TEST_CHROME: chrome }
  });
  let stdout = '';
  let stderr = '';
  server.stdout.on('data', data => { stdout += data; });
  server.stderr.on('data', data => { stderr += data; });
  const exited = once(server, 'close');
  let tab;
  try {
    const url = await wait(async () => (await readFile(join(profile, 'opened-url'), 'utf8').catch(() => '')).trim());
    assert.match(stderr, /Waiting for Design Review at http:\/\/127\.0\.0\.1:/);
    tab = await browser(profile);
    const { js, click } = tab;
    await wait(() => js(`location.href === ${JSON.stringify(url)} && !!document.querySelector('#submit-review')`));
    assert.equal(await js('document.querySelector("#review-submission").previousElementSibling.className'), 'integrity');
    assert.equal(await js('document.querySelectorAll("input[name=decision]:checked").length'), 0);
    assert.equal(await js('!!document.querySelector("[download], #copy-review, #export-focus")'), false);
    assert.equal(await js('document.querySelector("article").innerText.includes("raise ArgumentError")'), true);
    await click('#submit-review');
    assert.equal(await js('document.querySelector("#review-submission").checkValidity()'), false);
    const identity = await js('JSON.parse(document.body.dataset.focusIdentity)');
    await exercise({ ...tab, url, identity });
    assert.equal(await js('document.querySelector("#submit-review").disabled'), true);
    const [code] = await exited;
    assert.equal(code, 0, stderr);
    const result = JSON.parse(stdout);
    await writeFile(join(output, name + '-result.json'), stdout);
    await assert.rejects(fetch(url));
    return result;
  } finally {
    tab?.ws.close();
    if (server.exitCode === null) server.kill('SIGINT');
    await exited;
    const pid = Number(await readFile(join(profile, 'chrome-pid'), 'utf8').catch(() => ''));
    if (pid > 0) {
      try { process.kill(pid, 'SIGTERM'); } catch (error) { if (error.code !== 'ESRCH') throw error; }
    }
    await rm(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
  }
}

function choose(js, target, level) {
  return js(`(() => {
    const select = document.getElementById('focus-' + ${JSON.stringify(target)});
    select.value = ${JSON.stringify(level)};
    select.dispatchEvent(new Event('change', { bubbles: true }));
    return select.value;
  })()`);
}

function fill(js, id, text) {
  return js(`(() => {
    const field = document.getElementById(${JSON.stringify(id)});
    field.value = ${JSON.stringify(text)};
    field.dispatchEvent(new Event('input', { bubbles: true }));
  })()`);
}

const status = js => js('document.querySelector("#review-submission-status").textContent');
const selection = project => JSON.parse(run(project, ['focus-selection', design.version, design.sha256]));

const approved = await setup('approve');
const approval = await session(approved, 'approve', async ({ js, click, url, identity }) => {
  const post = (payload, headers = {}) => fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Origin: new URL(url).origin, ...headers },
    body: JSON.stringify(payload)
  });
  const base = { ...identity, schema_version: 1, decision: 'approve', overrides: [] };
  assert.equal((await fetch(new URL('/other', url))).status, 404);
  assert.equal((await post(base, { Origin: 'https://example.invalid' })).status, 403);
  assert.equal((await post(base, { 'Content-Type': 'text/plain' })).status, 403);
  for (const mismatch of [{ design: { ...design, sha256: '0'.repeat(64) } },
    { policy_sha256: '0'.repeat(64) }, { basis_sha256: '0'.repeat(64) }]) {
    const rejected = await post({ ...base, ...mismatch });
    assert.equal(rejected.status, 400);
    assert.match((await rejected.json()).message, /does not match/);
  }
  assert.equal(selection(approved).state, 'no_selection');
  assert.equal(await choose(js, 'BLOCK-001', 'walkthrough'), 'walkthrough');
  assert.equal(await choose(js, 'RATIONALE-001', 'summary'), 'summary');
  const switchOnce = `(() => {
    const realFetch = window.fetch;
    window.fetch = (url, options) => {
      window.fetch = realFetch;
      const body = JSON.parse(options.body);
      body.overrides[0].target_id = 'BLOCK-999';
      return realFetch(url, {...options, body:JSON.stringify(body)});
    };
  })()`;
  await js(switchOnce);
  await click('input[value=approve]');
  await click('#submit-review');
  assert.match(await wait(() => status(js)), /BLOCK-999|target/i);
  assert.equal(await js('document.querySelector("#submit-review").disabled'), false);
  assert.equal(await js('document.querySelector("#focus-BLOCK-001").value'), 'walkthrough');
  assert.equal(await js('document.querySelector("#focus-RATIONALE-001").value'), 'summary');
  assert.equal(selection(approved).state, 'no_selection');
  await click('#submit-review');
  assert.match(await wait(() => status(js)), /Design approval saved.*Resume Comprehension Workflow/);
});
assert.equal(approval.action, 'approved');
assert.equal(JSON.parse(run(approved, ['status'])).action, 'extract');
assert.deepEqual(selection(approved).selection.record.overrides, [
  { target_type: 'logical_block', target_id: 'BLOCK-001', level: 'walkthrough' },
  { target_type: 'design_rationale', target_id: 'RATIONALE-001', level: 'summary' }
]);

const clarified = await setup('clarify');
const question = 'Does “Café” preserve its final letter?';
const clarification = await session(clarified, 'clarify', async ({ js, click }) => {
  await choose(js, 'RATIONALE-001', 'agent_managed');
  await click('input[value=reject]');
  await click('input[value=clarify]');
  assert.equal(await js('document.querySelectorAll("input[name=decision]:checked").length'), 1);
  await click('#submit-review');
  assert.equal(await js('document.querySelector("#review-question").validity.valueMissing'), true);
  await fill(js, 'review-question', '  ');
  await click('#submit-review');
  assert.equal(await js('document.querySelector("#review-question").validity.customError'), true);
  await fill(js, 'review-question', question);
  await click('#submit-review');
  assert.match(await wait(() => status(js)), /clarification question was saved.*Resume Comprehension Workflow/);
});
assert.equal(clarification.record.question, question);
assert(!Object.hasOwn(clarification.record, 'answer'));
const clarificationState = JSON.parse(run(clarified, ['resume']));
assert.equal(clarificationState.action, 'decide');
assert.deepEqual(clarificationState.unanswered_clarifications, [clarification.path]);
assert.equal(selection(clarified).state, 'no_selection');
const answered = { ...clarification.record, answer: 'Yes. NFD separates the accent and leaves the base letter.' };
assert.deepEqual(JSON.parse(run(clarified, ['write', clarification.path], JSON.stringify(answered))), answered);

const rejected = await setup('reject');
const reason = 'The design should preserve non-Latin input.';
const rejection = await session(rejected, 'reject', async ({ js, click }) => {
  await choose(js, 'BLOCK-001', 'agent_managed');
  await click('input[value=reject]');
  await click('#submit-review');
  assert.equal(await js('document.querySelector("#review-reason").validity.valueMissing'), true);
  await fill(js, 'review-reason', reason);
  await click('#submit-review');
  assert.match(await wait(() => status(js)), /Design rejection saved.*Resume Comprehension Workflow/);
});
assert.equal(rejection.record.reason, reason);
assert.equal(JSON.parse(run(rejected, ['status'])).phase, 'design');
assert.equal(selection(rejected).state, 'no_selection');

const interrupted = await setup('interrupt');
const waiting = spawn(ruby, command(interrupted, 'serve-review', design.version, design.sha256));
let waitingLog = '';
let waitingOutput = '';
waiting.stderr.on('data', data => { waitingLog += data; });
waiting.stdout.on('data', data => { waitingOutput += data; });
const interruptedExit = once(waiting, 'close');
try {
  const url = await wait(() => waitingLog.match(/https?:\/\/\S+/)?.[0]);
  assert.equal((await fetch(url)).status, 200);
  waiting.kill('SIGINT');
  assert.equal((await interruptedExit)[0], 1);
  assert.equal(waitingOutput, '');
  await assert.rejects(fetch(url));
  assert.equal(JSON.parse(run(interrupted, ['status'])).action, 'decide');
  assert.equal(selection(interrupted).state, 'no_selection');
} finally {
  if (waiting.exitCode === null) waiting.kill('SIGINT');
  await interruptedExit;
}

console.log('PASS: real Ruby CLI + Chrome: browser launch, validation and retry, independent Focus, all three outcomes and one-shot process exit.');
console.log(output);
