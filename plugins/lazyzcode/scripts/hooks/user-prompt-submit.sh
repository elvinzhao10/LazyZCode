#!/usr/bin/env bash
# user-prompt-submit.sh — ZCode UserPromptSubmit hook: adaptive intake.
#
# Keeps the adaptive dual-entry logic:
#   1. runtime_freshness present in the event  -> scripts/runtime-freshness-entry.js resume
#   2. otherwise                               -> tooling/lazyzcode_adaptive_runtime.py
# Both are called only when present (graceful degradation when absent).
# Also detects context-pressure markers (ZCode has no PreCompact event, so
# compaction recovery is re-entered here) and LazyZCode command keywords.
#
# ZCode output contract: print EITHER strict JSON ({"additionalContext": "..."})
# OR nothing on stdout; diagnostics go to stderr. Nothing may block: ALWAYS
# exits 0, never emits a deny/continue-false payload.
set -uo pipefail

SCRIPT_DIR="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd -P -- "$SCRIPT_DIR/../.." && pwd -P)}"

# The Python program uses stdin for its source and fd 3 for the hook event.
if ! { exec 3<&0; } 2>/dev/null; then
    printf '%s\n' '{"error":"hook_input_unreadable"}' >&2
    exec 3</dev/null
fi

NOTES="$(ADAPTIVE_RUNTIME="$PLUGIN_ROOT/tooling/lazyzcode_adaptive_runtime.py" \
FRESHNESS_ENTRY="$PLUGIN_ROOT/scripts/runtime-freshness-entry.js" \
python3 -B - <<'PY'
import json
import os
import re
import signal
import subprocess
import sys

MAX_HOOK_INPUT_BYTES = 1024 * 1024
try:
    with os.fdopen(3, 'rb') as handle:
        event = handle.read(MAX_HOOK_INPUT_BYTES + 1)
except OSError:
    print('{"error":"hook_input_unreadable"}', file=sys.stderr)
    raw = '{'
else:
    if len(event) > MAX_HOOK_INPUT_BYTES:
        print(json.dumps({
            'error': 'hook_input_too_large', 'limit_bytes': MAX_HOOK_INPUT_BYTES,
        }, separators=(',', ':')), file=sys.stderr)
        raw = '{'
    else:
        raw = event.decode('utf-8', 'replace').replace('\r\n', '\n').replace('\r', '\n')

notes = []


def add(text):
    if text:
        notes.append(text)


def run(cmd, payload):
    try:
        proc = subprocess.run(cmd, input=payload.encode('utf-8'), stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, timeout=8)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return proc.stdout.decode('utf-8', 'replace').strip() or None


unparseable_input = False
try:
    payload = json.loads(raw)
    if not isinstance(payload, dict):
        payload = {}
except (json.JSONDecodeError, UnicodeDecodeError, RecursionError):
    payload = {}
    unparseable_input = True

prompt = payload.get('prompt') or payload.get('user_prompt') or payload.get('message') or ''
if not isinstance(prompt, str):
    prompt = ''

# --- Context-pressure markers (compaction recovery — no PreCompact in ZCode) ---
PRESSURE_MARKERS = (
    'context compacted',
    'context_length_exceeded',
    'skill descriptions were shortened',
    'context_too_large',
    "codex ran out of room in the model's context window",
)
pressure = next((m for m in PRESSURE_MARKERS if m in prompt.lower()), None)
if pressure:
    add(
        '[LazyZCode] Context pressure detected (marker: ' + pressure + '). '
        'Recover context before continuing: re-read the active run state under '
        '.lazyzcode/runs/ (state.json, events.jsonl) and the plan under .lazyzcode/plans/ '
        'instead of trusting stale in-context pointers.'
    )

# --- Adaptive dual-entry (degrade gracefully when machinery is absent) ---
directive = None
freshness = payload.get('runtime_freshness')
freshness_json = ''
if isinstance(freshness, str):
    freshness_json = freshness.strip()
elif freshness is not None:
    freshness_json = json.dumps(freshness, separators=(',', ':'))

freshness_entry = os.environ.get('FRESHNESS_ENTRY', '')
adaptive_runtime = os.environ.get('ADAPTIVE_RUNTIME', '')

class IntakeTimeout(Exception):
    pass


def expire_intake(_signum, _frame):
    raise IntakeTimeout


def build_intake(*, compact_direct=False):
    if not adaptive_runtime or not os.path.isfile(adaptive_runtime):
        return None
    if not hasattr(signal, 'SIGALRM'):
        argv = [sys.executable, adaptive_runtime]
        if compact_direct:
            argv.append('--compact-advisory')
        output = run(argv, raw)
        if output is None:
            return None
        try:
            return json.loads(output)
        except json.JSONDecodeError:
            return output
    sys.path.insert(0, os.path.dirname(adaptive_runtime))
    previous_handler = signal.signal(signal.SIGALRM, expire_intake)
    try:
        signal.alarm(8)
        from lazyzcode_adaptive_runtime import prompt_directive
        # The standalone router capped the UTF-8 re-encoding of repaired input.
        if '\ufffd' in raw and len(raw.encode('utf-8')) > MAX_HOOK_INPUT_BYTES:
            return prompt_directive(None)
        return prompt_directive(payload, compact_direct=compact_direct)
    except (ImportError, OSError, ValueError, SyntaxError, RecursionError, IntakeTimeout):
        return None
    finally:
        signal.alarm(0)
        signal.signal(signal.SIGALRM, previous_handler)


if freshness_json and freshness_entry and os.path.isfile(freshness_entry):
    result_text = run(['node', freshness_entry, 'resume'], freshness_json)
    if result_text is None:
        result_text = '{"status":"blocked","completion":"blocked","reason":"malformed-runtime-context"}'
    try:
        result = json.loads(result_text)
    except json.JSONDecodeError:
        result = {'status': 'blocked'}
    status = result.get('status', 'blocked') if isinstance(result, dict) else 'blocked'
    if status != 'resumed':
        blocked = 'blocked:capacity'
        if status == 'stale':
            blocked = 'blocked:stale-context'
        directive = {
            'kind': 'lazyzcode-adaptive-directive',
            'continuation': 'stale-rejected',
            'dispatched': blocked,
            'runtimeFreshness': result if isinstance(result, dict) else {'status': 'blocked'},
        }
        add('[LazyZCode] Adaptive continuation rejected (' + blocked + '). '
            'Resume via /lazy-start-work with a fresh plan; do not continue stale work.')
    else:
        directive = build_intake()
        if isinstance(directive, dict):
            directive['continuation'] = 'resumed'
            directive['runtimeFreshness'] = result
else:
    directive = build_intake(compact_direct=not pressure and not freshness_json)

if isinstance(directive, str):
    add(directive)

if isinstance(directive, dict):
    if directive.get('dispatched') == 'blocked:malformed-input':
        # Fail closed with a fixed directive (never echoing input) when the
        # event could not be resolved to a project root.
        directive = {
            'kind': 'lazyzcode-adaptive-directive',
            'dispatched': 'blocked:malformed-input',
            'persistence': 'skipped:malformed-input',
        }
    add('[LazyZCode] Adaptive intake directive: ' + json.dumps(directive, ensure_ascii=False, separators=(',', ':'), sort_keys=True))

# --- Command keyword detection (explicit entry routes) ---
KEYWORD_ROUTES = (
    (r'\bulw-loop\b', 'ulw-loop', '/lazy-ulw-loop'),
    (r'\bulw-plan\b', 'ulw-plan', '/lazy-ulw-plan'),
    (r'\bultrawork\b|\bulw\b', 'ultrawork', '/lazy-ultrawork'),
    (r'\bstart-work\b', 'start-work', '/lazy-start-work'),
    (r'\bhandoff\b', 'handoff', '/lazy-handoff'),
    (r'\bstop-continuation\b', 'stop-continuation', '/lazy-stop-continuation'),
    (r'\bralph-loop\b', 'ralph-loop', '/lazy-ralph-loop'),
    (r'\binit-deep\b', 'init-deep', '/lazy-init-deep'),
    (r'\breview-work\b', 'review-work', '/lazy-review-work'),
    (r'\bremove-ai-slops\b', 'remove-ai-slops', 'the `lazy-remove-ai-slops` skill'),
)
matched = set()
for pattern, keyword, route in KEYWORD_ROUTES:
    if re.search(pattern, prompt, re.I):
        matched.add(keyword)
        if keyword == 'ultrawork' and ('ulw-loop' in matched or 'ulw-plan' in matched):
            continue  # specific ulw-* keyword already routed
        if route.startswith('/'):
            add(f"[LazyZCode] Command keyword '{keyword}' detected — use the `{route}` command (skill `lazy-{keyword}`) for this request.")
        else:
            add(f"[LazyZCode] Command keyword '{keyword}' detected — use {route} for this request.")

if notes:
    print(json.dumps({'additionalContext': '\n'.join(notes)}))
PY
)" || NOTES=""

if [ -n "$NOTES" ]; then
    printf '%s\n' "$NOTES"
fi

exit 0
