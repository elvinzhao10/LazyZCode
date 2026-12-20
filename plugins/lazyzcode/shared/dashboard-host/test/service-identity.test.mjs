import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { mkdtemp, realpath, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { readReceipt, sign } from '../service-identity.mjs';
import { listen } from '../service-http.mjs';
import { testPython } from './fixture.mjs';

test('a signed stale PID cannot hide a live dashboard or disclose its credential to a reused port', async () => {
  const directory = await realpath(await mkdtemp(join(tmpdir(), 'dashboard-stale-pid-')));
  const credential = 'a'.repeat(64);
  const options = { directory, projectRoot: directory, projectId: 'project:stale', runId: null, python: testPython };
  const identity = { projectRoot: options.projectRoot, projectId: options.projectId, runId: options.runId,
    pid: 2147483647, started: 'old process', instance: 'b'.repeat(64), port: 0 };
  const save = async port => {
    identity.port = port;
    await writeFile(join(directory, 'receipt.json'), JSON.stringify({ identity, signature: sign(credential, identity) }), { mode: 0o600 });
  };
  try {
    await writeFile(join(directory, 'credential'), credential, { mode: 0o600 });
    const live = await listen({ ...options, port: 0 }, { credential, identity });
    try {
      await save(Number(new URL(live.origin).port));
      await assert.rejects(readReceipt(options), { code: 'IDENTITY_MISMATCH' });
    } finally { await live.close(); }
    assert.equal((await readReceipt(options)).absent, true);

    let headers;
    const unrelated = createServer((request, response) => {
      headers = request.headers;
      response.end('unrelated listener');
    });
    await new Promise((resolve, reject) => {
      unrelated.once('error', reject);
      unrelated.listen(0, '127.0.0.1', resolve);
    });
    try {
      await save(unrelated.address().port);
      assert.equal((await readReceipt(options)).absent, true);
      assert.equal(headers['x-dashboard-bootstrap'], undefined);
      assert.equal(headers.authorization, undefined);
      assert.equal(unrelated.listening, true);
    } finally { await new Promise(resolve => unrelated.close(resolve)); }
  } finally { await rm(directory, { recursive: true, force: true }); }
});
