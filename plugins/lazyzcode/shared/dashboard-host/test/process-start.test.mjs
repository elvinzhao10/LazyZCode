import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { chmod, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { started } from '../service-identity.mjs';
import { fixture, host, processCall, pythonEnvironment, testPython } from './fixture.mjs';

const macOnly = { skip: process.platform !== 'darwin' || !existsSync('/usr/bin/sandbox-exec') };
const recipe = '(version 1) (allow default) (deny process-exec (literal "/bin/ps"))';
const identityModule = new URL('../service-identity.mjs', import.meta.url).href;
const sandbox = (argv, environment = {}) => processCall(['/usr/bin/sandbox-exec', '-p', recipe, ...argv], '', environment);

test('process identity keeps ps as primary when selected Python is unavailable', async () => {
  const actual = await started(process.pid, '/missing/dashboard-python');
  assert.ok(actual);
  assert.equal(await started(2147483647, '/missing/dashboard-python'), null);
});

test('macOS denied ps uses selected Python and preserves live and absent identities', macOnly, async () => {
  const root = await mkdtemp(join(tmpdir(), 'dashboard-python-selection-'));
  const selected = join(root, 'selected-python'); const marker = join(root, 'calls');
  await writeFile(selected, '#!/bin/sh\nprintf "selected\\n" >> "$DASHBOARD_PYTHON_MARKER"\nexec "$DASHBOARD_TEST_PYTHON" "$@"\n');
  await chmod(selected, 0o700);
  try {
    const expected = await started(process.pid);
    const source = 'const { started } = await import(' + JSON.stringify(identityModule) + '); console.log(JSON.stringify([await started(' + process.pid + ', ' + JSON.stringify(selected) + '), await started(2147483647, ' + JSON.stringify(selected) + ')]));';
    const result = await sandbox([process.execPath, '--input-type=module', '-e', source], {
      ...pythonEnvironment, LAZYSERIES_PROJECT_PYTHON: '/missing/environment-python',
      DASHBOARD_TEST_PYTHON: testPython, DASHBOARD_PYTHON_MARKER: marker,
    });
    assert.equal(result.code, 0, result.stderr);
    assert.deepEqual(JSON.parse(result.stdout), [expected, null]);
    assert.equal((await readFile(marker, 'utf8')).trim().split('\n').length, 2);
  } finally { await rm(root, { recursive: true, force: true }); }
});

test('macOS denied ps fails closed when selected Python cannot inspect', macOnly, async () => {
  const source = 'const { started } = await import(' + JSON.stringify(identityModule) + '); try { await started(' + process.pid + ', "/missing/dashboard-python"); process.exitCode = 1; } catch (error) { console.log(error.code); }';
  const result = await sandbox([process.execPath, '--input-type=module', '-e', source]);
  assert.equal(result.code, 0, result.stderr);
  assert.equal(result.stdout.trim(), 'IDENTITY_INSPECTION_FAILED');
});

test('macOS denied ps preserves dashboard start status and verified stop', macOnly, async () => {
  const f = await fixture(); let live;
  const environmentPython = join(f.root, 'environment-python');
  await writeFile(environmentPython, '#!/bin/sh\ncase "$*" in *service-process-start.py*) exit 65;; esac\nexec "$DASHBOARD_TEST_PYTHON" "$@"\n');
  await chmod(environmentPython, 0o700);
  const invoke = action => sandbox([process.execPath, join(host, 'service.mjs'), action,
    ...f.binding.slice(0, 6), '--python', testPython], {
    ...pythonEnvironment, LAZYSERIES_PROJECT_PYTHON: environmentPython, DASHBOARD_TEST_PYTHON: testPython,
  });
  try {
    const start = await invoke('start'); assert.equal(start.code, 0, start.stderr);
    live = JSON.parse(start.stdout); assert.equal(live.status, 'running'); assert.ok(live.identity.started);
    const status = await invoke('status'); assert.equal(status.code, 0, status.stderr);
    assert.deepEqual(JSON.parse(status.stdout).identity, live.identity);
    const stop = await invoke('stop'); assert.equal(stop.code, 0, stop.stderr);
    assert.equal(JSON.parse(stop.stdout).cleanup, 'verified-absent'); live = null;
  } finally {
    if (live) await invoke('stop');
    await f.cleanup();
  }
});
