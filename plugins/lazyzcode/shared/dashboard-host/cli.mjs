#!/usr/bin/env node
import { realpathSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { capabilities } from './capabilities.mjs';
import { main as service } from './service.mjs';
import { ServiceError } from './service-files.mjs';

const browserRoutes = {
  desktop: {
    surface: 'desktop-browser',
    open: 'Open a Browser tab in the ZCode Desktop side pane and enter the returned URL in its address bar.',
    agent_handoff: 'In a local ZCode Desktop task, if built-in browser control is already available in the current session on the same machine as the dashboard, ask: Open <returned URL> in the built-in browser and verify that the dashboard Connect form appears. The user must read the protected access-key file locally and enter the key in that form. Do not read or enter the key for the user, put it in chat, change browser permissions, or enable browser control. Otherwise use the manual open route.',
  },
  system: {
    surface: 'system-browser',
    open: 'Open the returned URL in a browser on the machine running the dashboard.',
  },
};

export async function main(argv) {
  const [action, ...args] = argv;
  if (!['start', 'status', 'open', 'stop'].includes(action)) throw new ServiceError('INVALID_ARGV');
  const result = await service([action === 'open' ? 'start' : action, ...args]);
  return { ...result, entry: 'browser', capabilities, ...(action === 'open' ? { browser_routes: browserRoutes } : {}) };
}

if (import.meta.main ?? (process.argv[1] && (
  pathToFileURL(process.argv[1]).href === import.meta.url
  || pathToFileURL(realpathSync(process.argv[1])).href === import.meta.url
))) {
  main(process.argv.slice(2)).then(value => process.stdout.write(`${JSON.stringify(value)}\n`))
    .catch(error => {
      process.stderr.write(`${JSON.stringify({ status: 'rejected', code: error instanceof ServiceError ? error.code : 'SERVICE_FAILURE' })}\n`);
      process.exitCode = 65;
    });
}
