import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, realpath, rm, symlink, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { authorityFor } from '../service-adapter.mjs';
import { plugin, processCall } from './fixture.mjs';

test('ZCode Agent results expose only identified launches and completions without a run', async t => {
  const root = await realpath(await mkdtemp(join(tmpdir(), 'zcode-worker-')));
  t.after(() => rm(root, { recursive: true, force: true }));
  await mkdir(join(root, '.lazyzcode'));
  const input = { sessionId: 'session_1', cwd: root, toolName: 'Agent', hookEventName: 'PostToolUse',
    timestamp: '2026-12-19T02:55:37.106Z', toolInput: { prompt: 'private-prompt' } };
  const response = { status: 'completed', agentId: 'agent_1', agentType: 'explorer', content: 'private-content' };
  const invoke = event => processCall(['bash', join(plugin, 'scripts/hooks/post-tool-use.sh')], JSON.stringify({ ...input, ...event }));
  const read = async () => (await authorityFor({}).readProjectTelemetry(
    { projectRoot: root }, 'test:telemetry', { project_id: 'project:zcode', revision: 1 })).native_workers;
  for (const event of [{ toolResponse: { ...response, agentId: undefined } }, { toolResponse: response, session_id: 'other' },
    { toolResponse: { ...response, status: 'pending' } }, { toolName: 'Read', toolResponse: response }]) {
    assert.equal((await invoke(event)).code, 0);
  }
  assert.equal((await read()).state, 'unavailable');
  const start = await invoke({ toolResponse: { ...response, status: 'async_launched', isAsync: true } });
  assert.equal(start.stdout, '');
  assert.equal((await read()).workers[0].last_event, 'SubagentStart');
  await invoke({ tool_response: response, timestamp: '2026-12-19T02:55:38.106Z' });
  const history = await read();
  assert.equal(history.total, 1);
  assert.equal(history.workers[0].last_event, 'SubagentStop');
  assert.equal(history.workers[0].agent_id, 'agent_1');
  const ledger = join(root, '.lazyzcode/native-subagent-events.jsonl');
  assert.doesNotMatch(await readFile(ledger, 'utf8'), /private-/);
  await writeFile(ledger, 'x'.repeat(1024 * 1024 + 16) + '\n');
  await invoke({ toolResponse: { ...response, agentId: 'recent-1' } });
  assert.equal((await read()).workers[0].agent_id, 'recent-1');
  await rm(ledger);
  const target = join(root, 'sentinel');
  await writeFile(target, 'sentinel');
  await symlink(target, ledger);
  assert.equal((await invoke({ toolResponse: response })).code, 0);
  assert.equal(await readFile(target, 'utf8'), 'sentinel');
  assert.equal((await read()).state, 'unavailable');
});
