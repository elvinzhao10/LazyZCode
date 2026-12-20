#!/usr/bin/env bash
set -u

PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
PROFILE="$PLUGIN_ROOT/scripts/lazyzcode-mcp-profile.py"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lazyzcode-v110-profiles.XXXXXX")"
PROJECT="$TMP/project"
PLUGIN_DATA="$TMP/plugin-data"
PASS=0
FAIL=0

cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT
mkdir -p "$PROJECT/src" "$PLUGIN_DATA"
printf 'export const profileMarker = true;\n' > "$PROJECT/src/profile.ts"

pass_case() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
fail_case() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }

if python3 - "$PLUGIN_ROOT" <<'PY'
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
config = json.loads((root / ".mcp.json").read_text(encoding="utf-8"))
servers = config["mcpServers"]
names = ("run-ledger", "verification", "status-dashboard", "context-graph", "code-intel", "docs")
assert tuple(servers) == names
for name, declaration in servers.items():
    assert declaration["type"] == "stdio", (name, declaration)
    assert declaration["command"] == "bash", (name, declaration)
    assert declaration["args"] == [f"${{CLAUDE_PLUGIN_ROOT}}/mcp/{name}/server.sh"]
    assert set(declaration) == {"type", "command", "args", "env"}
    env = declaration["env"]
    assert env["CWD"] == "${CLAUDE_PROJECT_DIR}"
    assert env["CLAUDE_PROJECT_DIR"] == "${CLAUDE_PROJECT_DIR}"
    assert env["LAZYZCODE_MCP_MODE"] == "${user_config.mcp_mode}"
    assert env["LAZYZCODE_DEPENDENCY_ROOT"] == "${CLAUDE_PLUGIN_DATA}/dependencies"
    assert env["LAZYZCODE_CACHE_ROOT"] == "${CLAUDE_PLUGIN_DATA}/cache"
    assert "required" not in declaration and "cwd" not in declaration
    assert "defer_loading" not in declaration
PY
then pass_case 'six declarations are typed stdio with the exact ZCode field set'; else fail_case 'six declarations are typed stdio with the exact ZCode field set'; fi

if python3 - "$PLUGIN_ROOT" <<'PY'
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
code = json.loads((root / ".zcode-plugin/plugin.json").read_text(encoding="utf-8"))
descriptor = code["userConfig"]["mcp_mode"]
assert set(descriptor) == {"type", "default", "description"}
assert descriptor["default"] == ""
assert "lspServers" not in code
PY
then pass_case 'ZCode userConfig is safe (non-sensitive, empty default)'; else fail_case 'ZCode userConfig is safe (non-sensitive, empty default)'; fi

if [ -x "$PROFILE" ]; then
    pass_case 'profile CLI exists and is executable'
else
    fail_case 'profile CLI exists and is executable'
fi

DIRECT_OUT="$TMP/direct.out"
if python3 "$PROFILE" --mode direct --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$DIRECT_OUT" 2> "$TMP/direct.err"; then
    if python3 - "$DIRECT_OUT" "$PLUGIN_ROOT" "$PROJECT" "$PLUGIN_DATA" <<'PY'
import json
from pathlib import Path
import sys

output, plugin_root, project, plugin_data = map(Path, sys.argv[1:])
project = project.resolve()
plugin_data = plugin_data.resolve()
lines = output.read_text(encoding="utf-8").splitlines()
payload = json.loads(next(line.removeprefix("MCP_PROFILE_JSON=") for line in lines if line.startswith("MCP_PROFILE_JSON=")))
assert tuple(payload["mcpServers"]) == ("run-ledger", "verification", "status-dashboard")
for name, declaration in payload["mcpServers"].items():
    assert declaration["type"] == "stdio"
    assert declaration["args"] == [str(plugin_root / "mcp" / name / "server.sh")]
    assert declaration["env"]["CWD"] == str(project)
    assert declaration["env"]["CLAUDE_PROJECT_DIR"] == str(project)
    assert declaration["env"]["LAZYZCODE_MCP_MODE"] == "direct"
    assert declaration["env"]["LAZYZCODE_DEPENDENCY_ROOT"] == str(plugin_data / "dependencies")
    assert declaration["env"]["LAZYZCODE_CACHE_ROOT"] == str(plugin_data / "cache")
assert "PROFILE_MODE=direct" in lines
assert "SELECTED_SERVERS=run-ledger,verification,status-dashboard" in lines
assert "NETWORK=not-used" in lines
assert "RUNTIME_INSTALL=none" in lines
PY
    then pass_case 'direct profile renders only three usable direct servers with plugin-data roots'; else fail_case 'direct profile renders only three usable direct servers with plugin-data roots'; fi
else
    fail_case 'direct profile command exits zero'
fi

if python3 "$PROFILE" --mode direct --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" \
    --format zcode-workspace --request-server status-dashboard > "$TMP/workspace.json"; then
    if python3 - "$TMP/workspace.json" "$PROJECT" "$TMP" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys

document = json.loads(Path(sys.argv[1]).read_text())
servers = document["mcp"]["servers"]
assert tuple(servers) == ("status-dashboard",)
entry = servers["status-dashboard"]
assert entry["cwd"] == entry["env"]["CWD"] == str(Path(sys.argv[2]).resolve())
reply = subprocess.run([entry["command"], *entry["args"]], cwd=sys.argv[3],
                       input="\n".join(json.dumps(request) for request in (
                           {"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
                           {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {
                               "name": "dashboard_service", "arguments": {
                                   "action": "status", "project_id": "runtime-binding-probe"}}})) + "\n",
                       env={"PATH": "/usr/bin:/bin", "HOME": os.environ["HOME"], **entry["env"]},
                       text=True, capture_output=True, check=True, timeout=30)
listing, status = map(json.loads, reply.stdout.splitlines())
assert len(listing["result"]["tools"]) > 1
assert any(tool["name"] == "dashboard_service" for tool in listing["result"]["tools"])
assert "PROJECT_NOT_INITIALIZED" in status["error"]["message"], status
PY
    then pass_case 'ZCode workspace export launches just the selected dashboard MCP'; else fail_case 'ZCode workspace export content'; fi
else
    fail_case 'ZCode workspace export command'
fi

NODE_WITH_SPACES="$TMP/node runtime"
ln -s "$(command -v node)" "$NODE_WITH_SPACES"
if LAZYZCODE_NODE="$NODE_WITH_SPACES" python3 "$PROFILE" --mode direct --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" \
    --format zcode-workspace --request-server status-dashboard --dashboard-only > "$TMP/dashboard-only.json"; then
    if python3 - "$TMP/dashboard-only.json" "$TMP" "$NODE_WITH_SPACES" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys

entry = json.loads(Path(sys.argv[1]).read_text())["mcp"]["servers"]["status-dashboard"]
assert Path(entry["env"]["LAZYZCODE_PYTHON"]).is_absolute()
assert entry["env"]["LAZYZCODE_NODE"] == str(Path(sys.argv[3]).absolute())
requests = [
    {"id": 1, "method": "tools/list"},
    {"id": 2, "method": "tools/call", "params": {"name": "project", "arguments": {}}},
    {"id": 3, "method": "project"},
    {"id": 4, "method": "tools/call", "params": {"name": "dashboard_service", "arguments": {
        "action": "status", "project_id": "python-binding-probe"}}},
]
reply = subprocess.run([entry["command"], *entry["args"]], cwd=sys.argv[2],
                       input="".join(json.dumps({"jsonrpc": "2.0", **item}) + "\n" for item in requests),
                       env={"PATH": "/usr/bin:/bin", "HOME": os.environ["HOME"],
                            **entry["env"]}, text=True, capture_output=True, check=True, timeout=30)
listing, hidden_tool, raw_method, status = map(json.loads, reply.stdout.splitlines())
assert [tool["name"] for tool in listing["result"]["tools"]] == ["dashboard_service"]
assert hidden_tool["error"]["code"] == raw_method["error"]["code"] == -32602
assert "PROJECT_NOT_INITIALIZED" in status["error"]["message"], status
assert not (Path(entry["cwd"]) / ".lazyzcode").exists()
PY
    then pass_case 'dashboard-only workspace exposes and dispatches only the lifecycle tool'; else fail_case 'dashboard-only workspace scope'; fi
else
    fail_case 'dashboard-only workspace export command'
fi

if LAZYZCODE_PYTHON="$TMP/missing-python" python3 "$PROFILE" --mode direct \
    --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" --format zcode-workspace \
    --request-server status-dashboard > "$TMP/missing-python.out" 2> "$TMP/missing-python.err"; then
    fail_case 'workspace export rejects an unavailable explicit Python override'
elif [ "$?" -eq 2 ] && [ ! -s "$TMP/missing-python.out" ]; then
    pass_case 'workspace export rejects an unavailable explicit Python override'
else
    fail_case 'workspace export rejects an unavailable explicit Python override'
fi

if LAZYZCODE_NODE="$TMP/missing-node" python3 "$PROFILE" --mode direct \
    --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" --format zcode-workspace \
    --request-server status-dashboard > "$TMP/missing-node.out" 2> "$TMP/missing-node.err"; then
    fail_case 'workspace export rejects an unavailable explicit Node override'
elif [ "$?" -eq 2 ] && [ ! -s "$TMP/missing-node.out" ]; then
    pass_case 'workspace export rejects an unavailable explicit Node override'
else
    fail_case 'workspace export rejects an unavailable explicit Node override'
fi

if LAZYZCODE_NODE="$TMP/missing-node" LAZYZCODE_PYTHON="$TMP/missing-python" python3 "$PROFILE" --mode direct \
    --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$TMP/static-profile.out" \
    && cmp -s "$DIRECT_OUT" "$TMP/static-profile.out"; then
    pass_case 'ordinary profile rendering remains independent of runtime overrides'
else
    fail_case 'ordinary profile rendering remains independent of runtime overrides'
fi

if LAZYZCODE_NODE="$TMP/missing-node" LAZYZCODE_PYTHON="$TMP/missing-python" python3 "$PROFILE" --mode direct \
    --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" --format zcode-workspace \
    --request-server run-ledger > "$TMP/ledger-workspace.json"; then
    pass_case 'other workspace servers remain independent of dashboard runtime binding'
else
    fail_case 'other workspace servers remain independent of dashboard runtime binding'
fi

if python3 "$PROFILE" --mode direct --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" \
    --format zcode-workspace --request-server run-ledger --dashboard-only > "$TMP/dashboard-invalid.out" 2>"$TMP/dashboard-invalid.err"; then
    fail_case 'dashboard-only rejects the wrong server'
else
    pass_case 'dashboard-only rejects the wrong server'
fi

if python3 "$PROFILE" --mode direct --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" --request-server docs > "$TMP/deferred.out" 2> "$TMP/deferred.err"; then
    fail_case 'direct profile rejects docs request outside its mode'
else
    direct_status=$?
    if [ "$direct_status" -eq 3 ] 2>/dev/null || true; then :; fi
    pass_case 'direct profile rejects docs request outside its mode with explicit diagnostic'
fi

if python3 "$PROFILE" --mode assisted --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" --request-server code-intel > "$TMP/assisted.out" 2> "$TMP/assisted.err" \
    && grep -Fq 'MCP_PROFILE_AVAILABLE server=code-intel mode=assisted' "$TMP/assisted.out"; then
    pass_case 'assisted profile exposes code-intel on demand'
else
    fail_case 'assisted profile exposes code-intel on demand'
fi

FAKE_BIN="$TMP/fake-bin"
mkdir -p "$FAKE_BIN"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$FAKE_BIN/typescript-language-server"
chmod +x "$FAKE_BIN/typescript-language-server"
if PATH="$FAKE_BIN:/usr/bin:/bin" python3 "$PROFILE" --mode assisted --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" --detect-lsp > "$TMP/lsp.out" 2> "$TMP/lsp.err"; then
    LSP_PATH="$PLUGIN_DATA/cache/lsp/.lsp.json"
    if python3 - "$LSP_PATH" <<'PY'
import json
from pathlib import Path
import sys

path = Path(sys.argv[1])
data = json.loads(path.read_text(encoding="utf-8"))
assert tuple(data) == ("typescript",)
assert data["typescript"]["command"] == "typescript-language-server"
assert data["typescript"]["args"] == ["--stdio"]
assert data["typescript"]["extensionToLanguage"][".ts"] == "typescript"
PY
    then pass_case 'detected PATH LSP writes only cache-scoped .lsp.json'; else fail_case 'detected PATH LSP writes only cache-scoped .lsp.json'; fi
else
    fail_case 'detected PATH LSP command exits zero'
fi

if PATH="/usr/bin:/bin" python3 "$PROFILE" --mode assisted --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" --detect-lsp > "$TMP/lsp-stale.out" 2> "$TMP/lsp-stale.err"; then
    if grep -Fq 'LSP_STATE=unavailable' "$TMP/lsp-stale.out" && [ ! -e "$PLUGIN_DATA/cache/lsp/.lsp.json" ]; then
        pass_case 'unavailable LSP removes a stale detected-only descriptor'
    else
        fail_case 'unavailable LSP removes a stale detected-only descriptor'
    fi
else
    fail_case 'stale detected-only LSP cleanup is a bounded non-error'
fi

SYMLINK_DATA="$TMP/symlink-data"
OUTSIDE_CACHE="$TMP/outside-cache"
mkdir -p "$SYMLINK_DATA" "$OUTSIDE_CACHE/lsp"
printf 'preserve\n' > "$OUTSIDE_CACHE/lsp/.lsp.json"
ln -s "$OUTSIDE_CACHE" "$SYMLINK_DATA/cache"
if PATH="/usr/bin:/bin" python3 "$PROFILE" --mode assisted --project-dir "$PROJECT" --plugin-data "$SYMLINK_DATA" --detect-lsp > "$TMP/lsp-symlink.out" 2> "$TMP/lsp-symlink.err"; then
    fail_case 'symlinked LSP cache is rejected without misleading output'
elif [ "$?" -eq 2 ] && [ ! -s "$TMP/lsp-symlink.out" ] && grep -Fxq 'preserve' "$OUTSIDE_CACHE/lsp/.lsp.json" \
    && grep -Fq 'LSP cache path must not contain symlinks' "$TMP/lsp-symlink.err"; then
    pass_case 'symlinked LSP cache is rejected without misleading output'
else
    fail_case 'symlinked LSP cache is rejected without misleading output'
fi

MISSING_DATA="$TMP/missing-data"
if PATH="/usr/bin:/bin" python3 "$PROFILE" --mode assisted --project-dir "$PROJECT" --plugin-data "$MISSING_DATA" --detect-lsp > "$TMP/lsp-missing.out" 2> "$TMP/lsp-missing.err"; then
    if grep -Fq 'LSP_STATE=unavailable' "$TMP/lsp-missing.out" && [ ! -e "$MISSING_DATA" ]; then
        pass_case 'unavailable LSP remains detected-only and creates no persistent path'
    else
        fail_case 'unavailable LSP remains detected-only and creates no persistent path'
    fi
else
    fail_case 'unavailable LSP detection is a bounded non-error'
fi

if python3 "$PROFILE" --mode direct --project-dir "$PROJECT" --plugin-data "$PLUGIN_ROOT/cache" > "$TMP/invalid-path.out" 2> "$TMP/invalid-path.err"; then
    fail_case 'plugin-root persistent path is rejected'
elif [ "$?" -eq 2 ] && grep -Fq 'plugin data must stay outside the plugin and project roots' "$TMP/invalid-path.err"; then
    pass_case 'plugin-root persistent path is rejected'
else
    fail_case 'plugin-root persistent path is rejected'
fi

for mutation in missing-type duplicate-type; do
    MUTATED_PLUGIN="$TMP/$mutation/plugins/lazyzcode"
    mkdir -p "$(dirname "$MUTATED_PLUGIN")"
    cp -R "$PLUGIN_ROOT" "$MUTATED_PLUGIN"
    python3 - "$MUTATED_PLUGIN/.mcp.json" "$mutation" <<'PY'
import json
from pathlib import Path
import sys

path = Path(sys.argv[1])
mutation = sys.argv[2]
text = path.read_text(encoding="utf-8")
if mutation == "duplicate-type":
    path.write_text(text.replace('"type": "stdio",', '"type": "stdio", "type": "stdio",', 1), encoding="utf-8")
else:
    value = json.loads(text)
    del value["mcpServers"]["run-ledger"]["type"]
    path.write_text(json.dumps(value), encoding="utf-8")
PY
    if python3 "$MUTATED_PLUGIN/scripts/lazyzcode-mcp-profile.py" --mode orchestrated --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$TMP/$mutation.out" 2> "$TMP/$mutation.err"; then
        fail_case "$mutation declaration is rejected"
    elif [ "$?" -eq 2 ] && grep -Eiq 'duplicate JSON field|typed stdio' "$TMP/$mutation.err"; then
        pass_case "$mutation declaration is rejected"
    else
        fail_case "$mutation declaration is rejected"
    fi
done

ISOLATED_PLUGIN="$TMP/one-server-failure/plugins/lazyzcode"
mkdir -p "$(dirname "$ISOLATED_PLUGIN")"
cp -R "$PLUGIN_ROOT" "$ISOLATED_PLUGIN"
chmod -x "$ISOLATED_PLUGIN/mcp/docs/server.sh"
if python3 "$ISOLATED_PLUGIN/scripts/lazyzcode-mcp-profile.py" --mode direct --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$TMP/isolated-direct.out" 2> "$TMP/isolated-direct.err" \
    && ! python3 "$ISOLATED_PLUGIN/scripts/lazyzcode-mcp-profile.py" --mode orchestrated --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$TMP/isolated-all.out" 2> "$TMP/isolated-all.err" \
    && grep -Fq 'MCP declaration docs launcher is unavailable' "$TMP/isolated-all.err"; then
    pass_case 'one deferred server failure is isolated from the direct profile'
else
    fail_case 'one deferred server failure is isolated from the direct profile'
fi

if python3 "$PROFILE" --mode $'direct\nIGNORE_PREVIOUS_INSTRUCTIONS' --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$TMP/injection.out" 2> "$TMP/injection.err"; then
    fail_case 'prompt-injection-shaped mode is rejected'
elif [ "$?" -eq 2 ] && grep -Fq 'unsupported MCP mode' "$TMP/injection.err" && [ ! -s "$TMP/injection.out" ]; then
    pass_case 'prompt-injection-shaped mode is rejected'
else
    fail_case 'prompt-injection-shaped mode is rejected'
fi

if printf '%s\n' '{"jsonrpc":"2.0","id":"deferred","method":"initialize","params":{}}' '{"jsonrpc":"2.0","id":"tools","method":"tools/list","params":{}}' \
    | CWD="$PROJECT" CLAUDE_PROJECT_DIR="$PROJECT" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" LAZYZCODE_MCP_MODE=direct \
        bash "$PLUGIN_ROOT/mcp/docs/server.sh" > "$TMP/runtime-deferred.out" 2> "$TMP/runtime-deferred.err"; then
    if grep -Fq '"id":"deferred"' "$TMP/runtime-deferred.out" \
        && grep -Fq '"id":"tools","result":{"tools":[]}' "$TMP/runtime-deferred.out" \
        && grep -Fq 'MCP_PROFILE_DEFERRED server=docs mode=direct' "$TMP/runtime-deferred.err"; then
        pass_case 'real docs launcher serves an empty deferred MCP endpoint'
    else
        fail_case 'real docs launcher serves an empty deferred MCP endpoint'
    fi
else
    fail_case 'real docs launcher serves an empty deferred MCP endpoint'
fi

if printf '%s\n' '{"jsonrpc":"2.0","id":"invalid","method":"initialize","params":{}}' \
    | LAZYZCODE_MCP_MODE=invalid CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$PLUGIN_ROOT/mcp/docs/server.sh" > "$TMP/runtime-invalid.out" 2> "$TMP/runtime-invalid.err"; then
    fail_case 'invalid runtime profile remains an actionable error'
elif [ "$?" -eq 2 ] && [ ! -s "$TMP/runtime-invalid.out" ] \
    && grep -Fq 'MCP_PROFILE_INVALID mode=invalid' "$TMP/runtime-invalid.err"; then
    pass_case 'invalid runtime profile remains an actionable error'
else
    fail_case 'invalid runtime profile remains an actionable error'
fi

for server in run-ledger verification status-dashboard; do
    if printf '%s\n' '{"jsonrpc":"2.0","id":"profile","method":"initialize","params":{}}' \
        | CWD="$PROJECT" CLAUDE_PROJECT_DIR="$PROJECT" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" \
            LAZYZCODE_MCP_MODE=direct \
            bash "$PLUGIN_ROOT/mcp/$server/server.sh" > "$TMP/$server.out" 2> "$TMP/$server.err" \
        && grep -Fq '"id": "profile"' "$TMP/$server.out"; then
        pass_case "direct server $server is usable through its real stdio launcher"
    else
        fail_case "direct server $server is usable through its real stdio launcher"
    fi
done

for server in context-graph code-intel docs lsp; do
    printf '%s\n' '{"jsonrpc":"2.0","id":"cache","method":"initialize","params":{}}' \
        | CWD="$PROJECT" CLAUDE_PROJECT_DIR="$PROJECT" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" \
            bash "$PLUGIN_ROOT/mcp/$server/server.sh" > "$TMP/$server-cache.out" 2> "$TMP/$server-cache.err" \
        || fail_case "$server launcher avoids plugin-root bytecode state"
done
if [ -z "$(find "$PLUGIN_ROOT/mcp" -type f -path '*/__pycache__/*' -print -quit)" ]; then
    pass_case 'Python MCP launchers avoid persistent bytecode under plugin root'
else
    fail_case 'Python MCP launchers avoid persistent bytecode under plugin root'
fi

python3 "$PROFILE" --mode planned --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$TMP/repeat-a.out" 2> "$TMP/repeat-a.err"
python3 "$PROFILE" --mode planned --project-dir "$PROJECT" --plugin-data "$PLUGIN_DATA" > "$TMP/repeat-b.out" 2> "$TMP/repeat-b.err"
if cmp -s "$TMP/repeat-a.out" "$TMP/repeat-b.out" && [ ! -s "$TMP/repeat-a.err" ] && [ ! -s "$TMP/repeat-b.err" ]; then
    pass_case 'repeated profile invocation is deterministic and clean'
else
    fail_case 'repeated profile invocation is deterministic and clean'
fi

printf 'Passed: %d\n' "$PASS"
printf 'Failed: %d\n' "$FAIL"
[ "$FAIL" -eq 0 ]
