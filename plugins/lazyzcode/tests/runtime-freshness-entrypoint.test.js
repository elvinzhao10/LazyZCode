'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const test = require('node:test');

const PLUGIN = path.resolve(__dirname, '..');
const HOOK = path.join(PLUGIN, 'scripts', 'hooks', 'user-prompt-submit.sh');
const VERIFICATION_MCP = path.join(PLUGIN, 'mcp', 'verification', 'server.sh');

function sha(value) {
  return 'sha256:' + crypto.createHash('sha256').update(value).digest('hex');
}

function runtimeContext() {
  const binding = {
    plan_hash: sha('plan'), git_head: 'a'.repeat(40), package_version: '2.0.1',
    task_namespace: 'task-10', capability_fingerprint: sha('capability'),
    context_digest: sha('context'),
  };
  const summary = { next_action: 'continue targeted criterion' };
  const context_state = 'fresh-handoff';
  return {
    current: binding,
    handoff: {
      schema_version: 'lazyseries.handoff-snapshot.v1', binding, context_state, summary,
      snapshot_sha256: sha(JSON.stringify({ binding, context_state, summary })),
    },
    capacity: { available: true },
  };
}

function project(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'lazyzcode-runtime-entry-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  spawnSync('git', ['init', '-q', root]);
  fs.writeFileSync(path.join(root, 'tracked.txt'), 'fixture\n');
  spawnSync('git', ['-C', root, 'add', 'tracked.txt']);
  spawnSync('git', ['-C', root, '-c', 'user.name=Fixture', '-c', 'user.email=f@example.invalid', 'commit', '-qm', 'fixture']);
  return root;
}

function run(root, runtime_freshness, additional = {}) {
  const payload = { event: 'user_prompt_submit', cwd: root, session_id: 'todo10-entry', prompt: 'Fix the bounded task.', runtime_freshness, ...additional };
  const completed = spawnSync('bash', [HOOK], {
    input: JSON.stringify(payload), encoding: 'utf8',
    env: { ...process.env, CWD: root, CLAUDE_PLUGIN_ROOT: PLUGIN },
  });
  assert.equal(completed.status, 0, completed.stderr);
  // The shipped hook emits ZCode-safe JSON: the machine-readable directive is
  // carried inside additionalContext. Parse the embedded directive object.
  const outer = JSON.parse(completed.stdout);
  const context = typeof outer.additionalContext === 'string' ? outer.additionalContext : '';
  const start = context.indexOf('{');
  assert.notEqual(start, -1, context);
  return JSON.parse(context.slice(start));
}

test('routine direct prompt keeps a compact advisory while the CLI reports full context', t => {
  const root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'lazy-direct-advisory-')));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const request = { cwd: root, prompt: 'Draft a short status memo from these notes.' };
  const wrapped = run(root, undefined, request);
  const report = spawnSync('python3', ['-B', path.join(PLUGIN, 'tooling', 'lazyzcode_adaptive_runtime.py')], {
    input: JSON.stringify(request), encoding: 'utf8',
  });
  assert.equal(report.status, 0, report.stderr);
  const full = JSON.parse(report.stdout);
  for (const key of ['approval', 'executionIntent', 'explicitWorkflow', 'mode', 'stages', 'verificationLevel']) {
    assert.deepEqual(wrapped.decision[key], full.decision[key], key);
  }
  assert.equal(wrapped.dispatched, 'inactive:revision-unavailable');
  assert.deepEqual(wrapped.identity.revisionFingerprint, { digest: null, status: 'unavailable' });
  assert.ok(full.identity.requestDigest);
  assert.equal(wrapped.identity.requestDigest, undefined);
  assert.ok(Buffer.byteLength(JSON.stringify(wrapped)) < Buffer.byteLength(report.stdout) * 0.65);
  assert.equal(fs.readdirSync(root).length, 0);
});

test('continuation and redaction requests retain full advisory evidence', t => {
  const root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'lazy-full-advisory-')));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const continuing = run(root, undefined, { continuation_requested: true });
  assert.ok(continuing.identity.requestDigest);
  const syntheticKey = 'sk-' + 'a'.repeat(30);
  const warning = run(root, undefined, { prompt: `Fix the localized message mentioning ${syntheticKey}.` });
  assert.equal(warning.inputWarning, 'secret-like-content-redacted');
  assert.ok(warning.identity.requestDigest);
  assert.equal(JSON.stringify(warning).includes(syntheticKey), false);
});

test('shipped prompt hook resumes fresh handoff without replay', t => {
  const output = run(project(t), runtimeContext());
  assert.equal(output.continuation, 'resumed');
  assert.equal(output.runtimeFreshness.replay_required, false);
});

test('shipped prompt hook blocks every stale binding and compressed context', t => {
  const root = project(t);
  for (const field of ['plan_hash', 'git_head', 'package_version', 'task_namespace', 'capability_fingerprint', 'context_digest']) {
    const context = runtimeContext();
    context.current[field] += '-stale';
    const output = run(root, context);
    assert.equal(output.dispatched, 'blocked:stale-context', field);
    assert.equal(output.runtimeFreshness.requires_handoff_snapshot, true, field);
  }
  const cached = runtimeContext();
  cached.handoff.context_state = 'compressed-session-cache';
  assert.equal(run(root, cached).dispatched, 'blocked:stale-context');
});

test('shipped prompt hook blocks quota before presenting ready work', t => {
  const context = runtimeContext();
  context.capacity = { available: false, reason: 'quota-denied' };
  const output = run(project(t), context);
  assert.equal(output.dispatched, 'blocked:capacity');
  assert.equal(output.runtimeFreshness.completion, 'blocked');
});

test('shipped verification MCP namespaces evidence, blocks collision, escalates repeated flake, and blocks quota', t => {
  const root = project(t);
  const base = { task_namespace: 'task-10', criterion_id: 'criterion-a', worker_id: 'worker-a', evidence_name: 'result.log', status: 'passed', bytes: 'first', capacity: { available: true } };
  const calls = [
    base,
    { ...base, bytes: 'overwrite' },
    { ...base, evidence_name: 'flake.log', status: 'failed', flake_assertion: 'same assertion', bytes: 'failure one' },
    { ...base, evidence_name: 'flake.log', status: 'failed', flake_assertion: 'same assertion', bytes: 'failure two' },
    { ...base, evidence_name: 'quota.log', capacity: { available: false, reason: 'quota-denied' } },
  ].map((arguments_, index) => JSON.stringify({ jsonrpc: '2.0', id: index + 1, method: 'tools/call', params: { name: 'record_criterion_result', arguments: arguments_ } }));
  const completed = spawnSync('bash', [VERIFICATION_MCP], {
    cwd: root, input: calls.join('\n') + '\n', encoding: 'utf8',
    env: { ...process.env, CWD: root, CLAUDE_PLUGIN_ROOT: PLUGIN },
  });
  assert.equal(completed.status, 0, completed.stderr);
  const responses = completed.stdout.trim().split('\n').map(JSON.parse);
  assert.match(JSON.stringify(responses[0].result), /task-10.*criterion-a.*worker-a/);
  assert.match(responses[1].error.message, /EVIDENCE_NAME_COLLISION/);
  assert.match(JSON.stringify(responses[2].result), /retryable/);
  assert.match(JSON.stringify(responses[3].result), /comprehensive/);
  assert.match(JSON.stringify(responses[4].result), /quota-denied/);
});
