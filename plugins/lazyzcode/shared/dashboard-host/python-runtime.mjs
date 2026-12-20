import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { ServiceError } from './service-files.mjs';

const resolver = fileURLToPath(new URL('../../scripts/lazyzcode-python-resolver.sh', import.meta.url));
const resolvePython = String.raw`
source "$1"
resolved=$(type -P -- "$LAZYZCODE_PYTHON_RESOLVED") || exit 2
if [[ -n "$LAZYZCODE_PYTHON" ]]; then
  "$resolved" -B -c 'import sys; sys.exit(sys.version_info < (3, 10))' || exit 2
fi
printf '%s\n' "$resolved"`;

export function configurePython(explicit) {
  if (process.env.LAZYSERIES_PROJECT_PYTHON) return;
  try {
    process.env.LAZYSERIES_PROJECT_PYTHON = execFileSync('/bin/bash', ['-c', resolvePython, 'dashboard-python', resolver], {
      encoding: 'utf8',
      env: explicit ? { ...process.env, LAZYZCODE_PYTHON: explicit } : process.env,
      stdio: ['ignore', 'pipe', 'pipe'],
      timeout: 5000,
    }).trim();
  } catch {
    throw new ServiceError('PYTHON_RUNTIME_UNAVAILABLE');
  }
}
