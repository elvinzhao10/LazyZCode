#!/usr/bin/env bash
# post-tool-use.sh — ZCode PostToolUse hook: append tool-use summary to the
# active run's events.jsonl, grep changed files for AI-slop comment markers,
# and delegate to dynamic-rules.sh when present.
#
# ZCode output contract: print NOTHING on stdout; diagnostics go to stderr.
# Advisory only — ALWAYS exits 0.
set -uo pipefail

# Supply Python code separately so stdin remains the native hook event.
IFS= read -r -d '' hook_code <<'PY' || true
import datetime
import glob
import json
import os
import re
import stat
import sys

limit = 1048576
try:
    raw = sys.stdin.buffer.read(limit + 1)
except OSError:
    print('{"error":"hook_input_unreadable"}', file=sys.stderr)
    raise SystemExit(0)
if len(raw) > limit:
    print('{"error":"hook_input_too_large","limit_bytes":1048576}', file=sys.stderr)
    raise SystemExit(0)
try:
    payload = json.loads(raw.decode('utf-8', errors='replace'))
except (json.JSONDecodeError, RecursionError):
    raise SystemExit(0)

if not isinstance(payload, dict):
    raise SystemExit(0)

for snake, camel in (('tool_name', 'toolName'), ('tool_input', 'toolInput')):
    if camel in payload:
        if snake in payload and payload[snake] != payload[camel]:
            raise SystemExit(0)
        payload[snake] = payload[camel]

tool_name = payload.get('tool_name')
if not isinstance(tool_name, str):
    raise SystemExit(0)

cwd = payload.get('cwd', os.getcwd())
if not isinstance(cwd, str) or not cwd:
    raise SystemExit(0)

def observe_agent():
    for snake, camel in (('hook_event_name', 'hookEventName'), ('session_id', 'sessionId'), ('tool_response', 'toolResponse')):
        if snake in payload and camel in payload and payload[snake] != payload[camel]:
            return
    if payload.get('hook_event_name', payload.get('hookEventName')) != 'PostToolUse':
        return
    response = payload.get('tool_response', payload.get('toolResponse'))
    if not isinstance(response, dict):
        return
    if response.get('status') == 'completed':
        event = 'SubagentStop'
    elif response.get('status') == 'async_launched' and response.get('isAsync') is True:
        event = 'SubagentStart'
    else:
        return
    identifiers = {'session_id': payload.get('session_id', payload.get('sessionId')),
                   'agent_id': response.get('agentId'), 'agent_type': response.get('agentType')}
    for value in identifiers.values():
        if (not isinstance(value, str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._:@/+-]{0,159}', value)
                or re.fullmatch(r'sk-[A-Za-z0-9_-]{20,}', value)):
            return
    timestamp = payload.get('timestamp')
    if not isinstance(timestamp, str) or not timestamp.endswith('Z'):
        return
    observed = datetime.datetime.fromisoformat(timestamp[:-1] + '+00:00')
    record = dict(identifiers, event=event, completion_authority=False,
                  occurred_at=observed.isoformat(timespec='milliseconds').replace('+00:00', 'Z'))
    line = (json.dumps(record) + '\n').encode()
    directory = os.open(os.path.join(cwd, '.lazyzcode'), os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        flags = os.O_APPEND | os.O_CREAT | os.O_WRONLY | os.O_NOFOLLOW | os.O_NONBLOCK
        fd = os.open('native-subagent-events.jsonl', flags, 0o600, dir_fd=directory)
        try:
            info = os.fstat(fd)
            if stat.S_ISREG(info.st_mode) and info.st_nlink == 1:
                os.write(fd, line)
        finally:
            os.close(fd)
    finally:
        os.close(directory)

if tool_name == 'Agent' and isinstance(payload.get('cwd'), str) and os.path.isabs(cwd):
    try:
        observe_agent()
    except (OSError, ValueError, AttributeError, NotImplementedError):
        pass  # Optional project observation must not interrupt the existing run hook.

runs_dir = os.path.join(cwd, '.lazyzcode', 'runs')
if not os.path.isdir(runs_dir):
    raise SystemExit(0)

active_run = None
for run_dir in sorted(glob.glob(os.path.join(runs_dir, '*/'))):
    state_file = os.path.join(run_dir, 'state.json')
    try:
        with open(state_file, encoding='utf-8') as state_handle:
            state = json.load(state_handle)
    except FileNotFoundError:
        continue
    except (json.JSONDecodeError, IsADirectoryError, OSError):
        print(json.dumps({'error': 'active_state_unreadable'}), file=sys.stderr)
        continue
    if isinstance(state, dict) and state.get('status') in ('active', 'paused', 'created', 'planning', 'executing', 'blocked', 'verifying', 'reviewing'):
        active_run = run_dir
        break

if active_run is None:
    raise SystemExit(0)

event = {'tool': tool_name, 'timestamp': datetime.datetime.utcnow().isoformat() + 'Z'}
tool_input = payload.get('tool_input')
if not isinstance(tool_input, dict):
    tool_input = {}

changed_file = None
if tool_name in ('Write', 'Edit'):
    file_path = tool_input.get('file_path', tool_input.get('filePath'))
    if 'file_path' in tool_input and 'filePath' in tool_input and tool_input['file_path'] != tool_input['filePath']:
        file_path = None
    if isinstance(file_path, str) and file_path:
        event['files'] = [file_path]
        normalized_path = file_path.replace(chr(92), '/')
        if '.lazyzcode/' not in normalized_path and '/.zcode/' not in normalized_path and not normalized_path.endswith('zcode.md') and not normalized_path.endswith('AGENTS.md'):
            event['boundary_warning'] = 'write outside .lazyzcode/ - verify caller is implementer not orchestrator (G-016)'
        # --- AI-slop comment grep on the changed file ---
        if os.path.isfile(file_path):
            slop_markers = re.compile(
                r'(?:AI[- ]generated|generated (?:by|with)[^.\n]{0,40}AI|Co-Authored-By:[^\n]*(?:AI|assistant)|'
                r'AI (?:assistant|agent)[^\n]{0,40}(?:wrote|generated|created)|TODO\s*\(AI\))',
                re.I,
            )
            try:
                with open(file_path, encoding='utf-8', errors='replace') as file_handle:
                    for line_number, line in enumerate(file_handle, 1):
                        if slop_markers.search(line):
                            event['ai_slop_comment'] = f'line {line_number}'
                            break
            except OSError:
                pass

try:
    with open(os.path.join(active_run, 'events.jsonl'), 'a', encoding='utf-8') as event_handle:
        event_handle.write(json.dumps(event, default=str) + '\n')
except OSError:
    print(json.dumps({'error': 'events_append_failed'}), file=sys.stderr)
PY

# Keep replay available for installs that supply a local dynamic-rules hook.
hook_dir=${BASH_SOURCE[0]%/*}
if [ "$hook_dir" = "${BASH_SOURCE[0]}" ]; then hook_dir=.; fi
if [ -f "$hook_dir/dynamic-rules.sh" ]; then
    source "$hook_dir/bounded-input.bash"
    hook_read_input || exit 0
    python3 -c "$hook_code" <"$HOOK_INPUT_FILE"
    bash "$hook_dir/dynamic-rules.sh" <"$HOOK_INPUT_FILE" >/dev/null 2>&1 || true
else
    python3 -c "$hook_code"
fi
exit 0
