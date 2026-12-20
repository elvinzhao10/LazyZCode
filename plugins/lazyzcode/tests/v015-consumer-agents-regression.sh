#!/usr/bin/env bash
set -euo pipefail

PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="$PLUGIN_ROOT/scripts/ensure-consumer-agents.sh"
TEMPLATE="$PLUGIN_ROOT/templates/AGENTS.md"
SESSION_START="$PLUGIN_ROOT/scripts/hooks/session-start.sh"
TMP="$(CDPATH= cd -P -- "$(mktemp -d)" && pwd -P)"

cleanup() {
    rm -rf "$TMP"
}
trap cleanup EXIT

fail() {
    echo "FAIL: $1" >&2
    exit 1
}

expect_rejected() {
    local label="$1"
    shift
    if "$@" >"$TMP/output" 2>&1; then
        fail "$label was accepted"
    fi
    grep -qE 'must not be.*symlink|must be.*regular|must be set|unavailable' "$TMP/output" || fail "$label did not report a boundary rejection"
}

test -x "$HELPER" || fail "consumer AGENTS helper is missing: $HELPER"
test -f "$TEMPLATE" || fail "consumer AGENTS template is missing"

grep -qi 'explicit user instructions' "$TEMPLATE" || fail 'template does not prioritize user instructions'
grep -qE 'root.*zcode.md|zcode.md.*root' "$TEMPLATE" || fail 'template does not direct consumers to root zcode.md'
grep -qE 'child.*zcode.md|zcode.md.*child' "$TEMPLATE" || fail 'template does not direct consumers to child zcode.md'

mkdir -p "$TMP/absent"
env CWD="$TMP/absent" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER" >"$TMP/absent-output"
test -f "$TMP/absent/AGENTS.md" || fail 'helper did not create an absent AGENTS.md'
test ! -L "$TMP/absent/AGENTS.md" || fail 'helper created a symlinked AGENTS.md'
cmp "$TEMPLATE" "$TMP/absent/AGENTS.md" || fail 'created AGENTS.md differs from the consumer template'
grep -q 'AGENTS_STATUS=created' "$TMP/absent-output" || fail 'helper did not report created status'

mkdir -p "$TMP/existing"
printf 'consumer-owned instructions\nsecond line\n' > "$TMP/existing/AGENTS.md"
cp "$TMP/existing/AGENTS.md" "$TMP/existing-before"
env CWD="$TMP/existing" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER" >"$TMP/existing-output"
cmp "$TMP/existing-before" "$TMP/existing/AGENTS.md" || fail 'helper changed an existing AGENTS.md'
grep -q 'AGENTS_STATUS=preserved' "$TMP/existing-output" || fail 'helper did not report preserved status'

mkdir -p "$TMP/destination-link"
printf 'outside consumer instructions\n' > "$TMP/outside-agents"
cp "$TMP/outside-agents" "$TMP/outside-agents-before"
ln -s "$TMP/outside-agents" "$TMP/destination-link/AGENTS.md"
expect_rejected 'symlinked AGENTS.md destination' env CWD="$TMP/destination-link" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER"
cmp "$TMP/outside-agents-before" "$TMP/outside-agents" || fail 'symlinked destination altered outside data'

mkdir -p "$TMP/real-root"
ln -s "$TMP/real-root" "$TMP/root-link"
expect_rejected 'symlinked project root' env CWD="$TMP/root-link" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER"
test ! -e "$TMP/real-root/AGENTS.md" || fail 'symlinked project root received an AGENTS.md'

mkdir -p "$TMP/outside-cwd/project"
ln -s "$TMP/outside-cwd" "$TMP/linked-parent"
expect_rejected 'CWD with symlinked ancestor' env CWD="$TMP/linked-parent/project" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER"
test ! -e "$TMP/outside-cwd/project/AGENTS.md" || fail 'CWD symlinked ancestor wrote an outside AGENTS.md'

mkdir -p "$TMP/relative-cwd"
(
    cd -- "$TMP/relative-cwd"
    CWD=. CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER"
) >"$TMP/relative-cwd-output"
test -f "$TMP/relative-cwd/AGENTS.md" || fail 'relative CWD did not create an AGENTS.md'
grep -q 'AGENTS_STATUS=created' "$TMP/relative-cwd-output" || fail 'relative CWD did not report created status'

mkdir -p "$TMP/outside-relative-cwd/project"
ln -s "$TMP/outside-relative-cwd" "$TMP/relative-linked-parent"
if (
    cd -- "$TMP/relative-linked-parent/project"
    CWD=. CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER"
) >"$TMP/relative-linked-cwd-output" 2>&1; then
    fail 'relative CWD with symlinked process ancestor was accepted'
fi
grep -q 'must not be.*symlink' "$TMP/relative-linked-cwd-output" || fail 'relative CWD with symlinked process ancestor did not report a boundary rejection'
test ! -e "$TMP/outside-relative-cwd/project/AGENTS.md" || fail 'relative CWD symlinked process ancestor wrote an outside AGENTS.md'

mkdir -p "$TMP/outside-plugin/plugin-root/templates" "$TMP/plugin-root-project"
cp "$TEMPLATE" "$TMP/outside-plugin/plugin-root/templates/AGENTS.md"
ln -s "$TMP/outside-plugin" "$TMP/linked-plugin-parent"
expect_rejected 'plugin root with symlinked ancestor' env CWD="$TMP/plugin-root-project" CLAUDE_PLUGIN_ROOT="$TMP/linked-plugin-parent/plugin-root" bash "$HELPER"
test ! -e "$TMP/plugin-root-project/AGENTS.md" || fail 'plugin root symlinked ancestor created an AGENTS.md'

mkdir -p "$TMP/session"
printf 'session-owned instructions\n' > "$TMP/session/AGENTS.md"
cp "$TMP/session/AGENTS.md" "$TMP/session-before"
printf '{"cwd":"%s"}\n' "$TMP/session" | CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$SESSION_START" >"$TMP/session-output"
cmp "$TMP/session-before" "$TMP/session/AGENTS.md" || fail 'SessionStart changed AGENTS.md'

mkdir -p "$TMP/session-absent"
printf '{"cwd":"%s"}\n' "$TMP/session-absent" | CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$SESSION_START" >"$TMP/session-absent-output"
test ! -e "$TMP/session-absent/AGENTS.md" || fail 'SessionStart created an AGENTS.md'

expect_rejected 'missing CWD' env -u CWD CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$HELPER"
expect_rejected 'missing plugin root' env -u CLAUDE_PLUGIN_ROOT CWD="$TMP/absent" bash "$HELPER"
expect_rejected 'empty plugin root' env CWD="$TMP/absent" CLAUDE_PLUGIN_ROOT='' bash "$HELPER"

echo 'PASS: consumer AGENTS regression'

python3 - "$PLUGIN_ROOT" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

plugin = Path(sys.argv[1])
is_kimi = (plugin / "kimi.plugin.json").is_file()
product = "lazykimi" if is_kimi else "lazyzcode"
hook = Path(os.environ.get("SESSION_START_UNDER_TEST", str(plugin / ("hooks/session-start.sh" if is_kimi else "scripts/hooks/session-start.sh"))))

with tempfile.TemporaryDirectory(prefix="lazy-session-history-") as directory:
    root = Path(directory)
    binary = root / "bin"
    binary.mkdir()
    wrapper = binary / "python3"
    wrapper.write_text('#!/usr/bin/env bash\nprintf "python3\\n" >> "$TRACE_FILE"\nexec "$REAL_PYTHON" "$@"\n')
    wrapper.chmod(0o755)
    env = dict(os.environ, PATH=str(binary) + os.pathsep + os.environ["PATH"], REAL_PYTHON=sys.executable, PYTHONDONTWRITEBYTECODE="1", CLAUDE_PLUGIN_ROOT=str(plugin))
    for key in ("ZCODE_PLUGIN_ROOT", "KIMI_PLUGIN_ROOT", "LAZYKIMI_PLUGIN_ROOT"):
        env.pop(key, None)

    def invoke(name, states):
        # Given an isolated project with ordered history and unchanged state bytes.
        project = root / name
        runs = project / ("." + product) / "runs"
        runs.mkdir(parents=True)
        for run_name, state in states:
            target = runs / run_name / "state.json"
            target.parent.mkdir(parents=True)
            target.write_bytes(state if isinstance(state, bytes) else json.dumps(state).encode())
        before = {str(path): path.read_bytes() for path in runs.rglob("state.json")}
        trace = root / (name + ".trace")
        trace.write_text("")
        # When the real declared hook receives SessionStart JSON.
        result = subprocess.run(["bash", str(hook)], input=json.dumps({"hook_event_name": "SessionStart", "source": "resume", "cwd": str(project)}), text=True, capture_output=True, cwd=plugin if is_kimi else project, env=dict(env, TRACE_FILE=str(trace), CLAUDE_PROJECT_DIR=str(project)), timeout=20)
        # Then protocol output remains advisory and project run records stay unchanged.
        assert result.returncode == 0, result.stderr
        payload = json.loads(result.stdout)
        assert set(payload) == {"additionalContext"}
        assert "SESSIONSTART_READINESS=full" in payload["additionalContext"]
        assert before == {str(path): path.read_bytes() for path in runs.rglob("state.json")}
        return payload["additionalContext"], len(trace.read_text().splitlines())

    active = {"status": "active", "plan_name": "FIRST_MARKER", "progress": {"completed": 2, "total": 3}}
    small, small_processes = invoke("one-active", [("zz-active", active)])
    history = [(f"{index:03d}", {"status": "completed"}) for index in range(80)]
    large, large_processes = invoke("with-history", history + [("zz-active", active)])
    assert small == large
    assert large_processes == small_processes, ("history must not launch a process per run", small_processes, large_processes)
    print(f"PASS history process count remains constant: {small_processes} == {large_processes}")

    for status in ("active", "paused", "executing", "verifying", "reviewing"):
        context, _ = invoke(status, [("a", dict(active, status=status)), ("z", dict(active, plan_name="SECOND_MARKER"))])
        assert "FIRST_MARKER" in context and "SECOND_MARKER" not in context
        assert f"status: {status}, progress: 2/3" in context
    print("PASS first eligible run and all five recoverable statuses")

    invalid = [("00-json", b"{"), ("01-array", []), ("02-null", None), ("03-encoding", b"\xff"), ("04-deep", b"[" * 2000 + b"]" * 2000)]
    context, _ = invoke("invalid-and-paths", invalid + [(".hidden", dict(active, plan_name="HIDDEN_MARKER")), ("space and\nnewline", active)])
    assert "FIRST_MARKER" in context and "HIDDEN_MARKER" not in context
    print("PASS invalid records skipped, hidden excluded, spaces and newlines retained")

    context, _ = invoke("fallbacks", [("a", {"status": "active", "run_id": "RUN_ID_MARKER", "progress": None})])
    assert ("RUN_ID_MARKER" in context) == is_kimi
    assert "progress: ?/?" in context
    context, _ = invoke("checkboxes", [("a", dict(active, progress={"completed_checkboxes": 4, "total_checkboxes": 7, "completed": 99, "total": 99}))])
    assert "progress: 4/7" in context
    context, _ = invoke("empty", [])
    assert "FIRST_MARKER" not in context
    print("PASS product plan fallback, malformed progress, checkbox precedence, and empty history")
PY
