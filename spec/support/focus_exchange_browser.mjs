import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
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
const input = JSON.parse(await readFile(join(fixture, 'assessments.json'), 'utf8'));
const draft = await readFile(join(fixture, 'draft.md'), 'utf8') + [
  '', '## Reviewable concepts', '', '### CONCEPT-001 · Accent normalization', '',
  'Separate combining marks from the base letter.', '', '### CONCEPT-002 · Slug separator', '',
  'A hyphen separates words.', ''
].join('\n');
const { design } = input;
design.sha256 = createHash('sha256').update(draft).digest('hex');
const assessments = JSON.stringify(input);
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
  run(project, ['draft', design.version, '-'], draft);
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
    await wait(() => js('!document.getAnimations().some(animation => animation.playState === "running")'));
    const point = await js(`(() => {
      const element = document.querySelector(${JSON.stringify(selector)});
      element.scrollIntoView({block:'center'});
      const rect = element.getBoundingClientRect();
      return {x:rect.left + rect.width / 2, y:rect.top + rect.height / 2};
    })()`);
    await cdp('Input.dispatchMouseEvent', { type: 'mousePressed', ...point, button: 'left', clickCount: 1 });
    await cdp('Input.dispatchMouseEvent', { type: 'mouseReleased', ...point, button: 'left', clickCount: 1 });
  };
  return { ws, js, click, cdp };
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
    assert.equal(await js('document.querySelector("#review-submission").previousElementSibling.id'), 'annotation-overview');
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
  await click('[data-annotate="CONCEPT-001"]');
  await fill(js, 'annotation-comment', 'Consider handling accents in the existing conversion.');
  await click('#annotation-editor button[type=submit]');
  await click('input[value=approve]');
  await click('#submit-review');
  assert.match(await status(js), /explicitly discard the draft annotations/);
  assert.equal(JSON.parse(run(approved, ['status'])).action, 'decide');
  await click('#discard-annotations');
  assert.match(await status(js), /Draft annotations discarded/);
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

const feedbackProject = await setup('feedback');
const question = 'Does “Café” preserve its final letter?';
const feedback = await session(feedbackProject, 'feedback', async ({ js, click, cdp }) => {
  const viewport = (width, height) => cdp('Emulation.setDeviceMetricsOverride', {
    width, height, deviceScaleFactor: 1, mobile: false
  });
  await viewport(1280, 840);
  assert.equal(await js('document.querySelector("#annotation-panel").hidden'), true);
  const readerWidth = await js('document.querySelector(".reader").clientWidth');
  await click('[data-annotate="CONCEPT-001"]');
  assert.match(await js('document.querySelector("#annotation-target").textContent'), /New Concept · CONCEPT-001/);
  assert.match(await js('document.querySelector("#annotation-context").textContent'), /Separate combining marks/);
  assert.equal(await js('document.querySelector("#CONCEPT-001").classList.contains("annotation-selected")'), true);
  await wait(() => js('document.querySelector("#annotation-panel").clientWidth >= innerWidth * .35'));
  assert.ok(await js('document.querySelector(".reader").clientWidth') < readerWidth * .66);
  await fill(js, 'annotation-comment', 'Use the existing normalization function.');
  await click('#close-annotation');
  assert.equal(await js('document.querySelector("#annotation-panel").hidden'), true);
  assert.equal(await js('document.querySelector("#annotation-list").children.length'), 0);
  await click('[data-annotate="CONCEPT-001"]');
  await fill(js, 'annotation-comment', 'Use the existing normalization function.');
  await click('#annotation-editor button[type=submit]');
  await click('[data-annotate="CONCEPT-001"]');
  assert.equal(await js('document.querySelector("#annotation-comment").value'), 'Use the existing normalization function.');
  await fill(js, 'annotation-comment', 'Keep accent handling in the existing conversion.');
  await click('#annotation-editor button[type=submit]');

  for (let i = 0; i < 2; i++) {
    await click('[data-annotate="CONCEPT-001"]');
    await click('#add-annotation');
    assert.equal(await js('document.querySelector("#annotation-comment").value'), '');
    await fill(js, 'annotation-comment', 'Document how accents are detected.');
    await click('#annotation-editor button[type=submit]');
  }
  assert.equal(await js('document.querySelector("[data-annotate=CONCEPT-001]").textContent'), '3');
  await click('#annotation-list li:nth-child(2) button');
  assert.equal(await js('document.querySelector("#annotation-comment").value'), 'Document how accents are detected.');
  await fill(js, 'annotation-comment', 'Document which accents are detected.');
  await click('#annotation-editor button[type=submit]');
  await click('#annotation-list li:nth-child(3) button');
  assert.equal(await js('document.querySelector("#annotation-comment").value'), 'Document how accents are detected.');
  await click('#remove-annotation');
  assert.equal(await js('document.querySelector("[data-annotate=CONCEPT-001]").textContent'), '2');

  await click('#review-outline a[href="#RATIONALE-001"]');
  assert.equal(await js('location.hash'), '#RATIONALE-001');
  await click('[data-annotate="RATIONALE-001"]');
  await fill(js, 'annotation-category', 'clarify');
  await fill(js, 'annotation-comment', question);
  await wait(() => js('document.querySelector("#annotation-panel").clientWidth >= innerWidth * .37'));
  const { data } = await cdp('Page.captureScreenshot', { format: 'png' });
  await writeFile(join(output, 'annotation-panel.png'), Buffer.from(data, 'base64'));
  await click('#annotation-editor button[type=submit]');
  assert.equal(await js('document.querySelector("#annotation-list").children.length'), 3);

  await viewport(390, 750);
  await js('document.querySelector("#BLOCK-001").closest("pre").scrollLeft = 100');
  assert.ok(await js('document.querySelector("#BLOCK-001").closest("pre").scrollLeft > 0'));
  await click('[data-annotate="BLOCK-001"]');
  assert.equal(await js('document.querySelector("#BLOCK-001").closest("pre").scrollLeft'), 0);
  assert.match(await js('document.querySelector("#annotation-target").textContent'), /Logical Block · BLOCK-001/);
  assert.match(await js('document.querySelector("#annotation-context").textContent'), /BLOCK-001/);
  assert.equal(await js('document.querySelector("#annotation-panel").getBoundingClientRect().right'), 390);
  assert.equal(await js('document.querySelector(".reader").getBoundingClientRect().width'), 390);
  assert.ok(await js('document.querySelector("#annotation-panel").getBoundingClientRect().top') > 0);
  await fill(js, 'annotation-category', 'correct');
  await fill(js, 'annotation-comment', 'Keep valid base letters when filtering marks.');
  await click('#annotation-editor button[type=submit]');
  assert.equal(await js('document.querySelector("#annotation-list").children.length'), 4);
  assert.equal(await js('document.querySelector("#annotation-panel").hidden'), true);
  await viewport(1280, 840);
  assert.notEqual(await js('getComputedStyle(document.body).transitionDuration'), '0s');
  await cdp('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });
  assert.equal(await js('getComputedStyle(document.body).transitionDuration'), '0s');
  assert.equal(JSON.parse(run(feedbackProject, ['resume'])).action, 'decide');
  assert.equal(selection(feedbackProject).state, 'no_selection');

  await click('input[value=feedback]');
  await fill(js, 'overall-feedback', 'Keep the normalization approach.');
  await click('#submit-review');
  assert.match(await wait(() => status(js)), /Design feedback saved.*next minor revision.*Resume Comprehension Workflow/);
});
assert.equal(feedback.record.overall_feedback, 'Keep the normalization approach.');
assert.deepEqual(feedback.record.annotations, [
  { target_type: 'new_concept', target_id: 'CONCEPT-001', category: 'simplify',
    comment: 'Keep accent handling in the existing conversion.' },
  { target_type: 'new_concept', target_id: 'CONCEPT-001', category: 'simplify',
    comment: 'Document which accents are detected.' },
  { target_type: 'design_rationale', target_id: 'RATIONALE-001', category: 'clarify', comment: question },
  { target_type: 'logical_block', target_id: 'BLOCK-001', category: 'correct', comment: 'Keep valid base letters when filtering marks.' }
]);
const feedbackState = JSON.parse(run(feedbackProject, ['resume']));
assert.equal(feedbackState.action, 'revise');
assert.equal(feedbackState.feedback, 'versions/v1.0/decision.json');
assert.equal(selection(feedbackProject).state, 'no_selection');

const rejected = await setup('reject');
const reason = 'The design should preserve non-Latin input.';
const rejection = await session(rejected, 'reject', async ({ js, click }) => {
  await choose(js, 'BLOCK-001', 'agent_managed');
  await click('input[value=feedback]');
  await click('#submit-review');
  assert.match(await status(js), /Enter an annotation or overall feedback/);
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

console.log('PASS: real Ruby CLI + Chrome: browser launch, validation and retry, independent Focus, all three outcomes, responsive annotations and one-shot process exit.');
console.log(output);
