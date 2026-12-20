# LazyZCode 1.4.1 native integration

Release 1.4.1: 2026-11-01. The maintainer authorized final audit and publication; published tags and release assets are the distribution authority.

ZCode uses its native marketplace/plugin route. Hooks are discovered from the plugin, reload on a new session or `/reload`, and preserve the host stop-continuation ceiling; project hooks are not a substitute.

## Native versus portable behavior

The app owns plugin discovery, native tools, user settings, model/provider selection, permissions and live sessions. This package contributes the appropriate manifests/project assets and bridges. The shared local dashboard, verification and run ledger remain package capabilities; a working browser fallback is not native embedding. Do not start a parallel loop/scheduler or copy host settings into package state. Simple requests stay direct.

## Current host versions

The official installer and December 15 changelog list ZCode Desktop 4.2.1,
with macOS 13 or later required. Start a new session or use
`/reload` after hook changes. Current ZCode matches actual `ApplyPatch`
events against Write/Edit hooks. Restricted LazyZCode roles use
single-path Write/Edit for their permitted files so the hook can check
each destination.
[Install](https://zcode.z.ai/en/docs/install) · [Releases](https://zcode.z.ai/en/changelog) · [Hooks](https://zcode.z.ai/en/docs/hooks)

The PreToolUse adapter accepts native camelCase and Claude-compatible
snake_case tool fields. It checks duplicate fields for consistency, then
passes one normalized event to the existing role and path checks. The
hook's fixture suite covers both spellings. Live event delivery from
ZCode Desktop 4.2.0 still requires an authenticated session.

For a user-selected Dynamic Workflow, keep dispatch, stop, and resume
in its native run. Match concurrency to independent phases and reuse
stage artifacts for the acceptance check they cover. ZCode 4.2.1
shows a card when usage limits pause a workflow and remembers if you
disable automatic continuation. Check the native run status before
resuming. Keep any completed scope results for that continuation.
ZCode restricts workflow execution to its declared commands. For a workflow
generated in chat, use the confirmation card to review the phases,
worker model, and concurrency.
For a saved workflow, use `.dwf.ts` in the project or user workflow
directory. The 4.2.0 bundled app-server listed these scopes separately,
re-read an edited script, and reported an invalid script in the project.
This confirms native discovery. Signed-in Desktop execution remains a
live check.
[Dynamic Workflows](https://zcode.z.ai/en/docs/workflow)

For a decision brief grounded in local materials, copy the
[evidence synthesis example](../examples/workflows/evidence-synthesis.dwf.ts)
to the selected project's `.zcode/workflows/` directory. Open
**Automations → Workflows → Run** and supply the brief and a workspace
evidence scope. Add a second scope only when it can be reviewed
independently. For larger jobs, put one independent assignment per line
in **Additional scopes**. Group related short checks in a single assignment.
The workflow ignores blank lines and duplicate scopes. One scope returns its
review directly. Multiple scopes use ZCode's concurrency setting. A review
can pass a specific decision-changing question and its source references
to a peer. Each requested check becomes ready when its source review finishes.
The native concurrency limit still governs dispatch, and synthesis waits for
all available findings. The brief keeps any question a peer could not check.
When a review rejects within the
script, it keeps the completed findings and names each missing scope. For a
new run after a partial result, supply **Evidence revision** in the first run
and reuse that value with the returned **checkpoint**, the same decision brief,
and the desired scope list. Use a revision that identifies those evidence
inputs. Only missing reviews and peer checks are dispatched. If the evidence
changes, use a new revision and list every affected scope in **Changed scopes**,
one exact scope per line. Include peer checks that consumed a changed source by
listing their review scopes too. The workflow refreshes those scopes and retains
the independent checkpoint results. Start fresh if you cannot identify the full
change. If a provider error stops the whole
workflow before it returns a result, resolve the provider issue and use
ZCode's **Resume run** on that run.
Review the saved script and its
arguments before pressing **Run**. That action starts a new session
immediately.
[Saved workflow launch behavior](https://github.com/zai-org/ZCode/blob/82a618d43999f50b22115cfba5d602ec2c6b9e8b/docs/dynamic-workflow/launch.md)

## Open the dashboard in the browser

Call the status-dashboard MCP tool `dashboard_service` with `action: open`
and the project ID. Omit `run_id` to open an initialized project dashboard.
Pass an existing run ID when you want its run views. The response includes
manual routes for ZCode Desktop and a same-machine system browser.

The Desktop route also provides an `agent_handoff`. In a local ZCode Desktop
task, if built-in browser control is already available in the current session
on the dashboard machine, ask: **Open `<returned URL>` in the built-in browser
and verify that the dashboard Connect form appears.** The user reads the
protected access-key file locally and enters the key in that form. The agent
must not read or enter the key, put it in chat, change browser permissions, or
enable browser control. When the capability is unavailable, use the manual
route below. This handoff does not require a CLI or slash subcommand.
[Browser automation](https://zcode.z.ai/en/docs/browser-use)

In a local Desktop task with the full plugin and negotiated MCP Apps
support, call `open_dashboard` to get a launcher card. Choose **Open in
Browser** to hand the loopback address to ZCode. Complete authentication
in the dashboard with the protected local access-key file. The card's
payload contains the address, scope, and workspace-relative credential-file
location, never the key. The signed-in 4.2.0 click remains
an acceptance check.
[ZCode 4.2 UI plugin API](https://github.com/zai-org/ZCode/blob/82a618d43999f50b22115cfba5d602ec2c6b9e8b/UI_PLUGIN.en.md)

In ZCode Desktop, expand the side pane and choose **+ → Browser**. Paste
the returned URL into the address bar. Manual navigation works with agent
browser control turned off. Agent control uses **Settings → Browser Use**
and applies to new tasks. For a service on an SSH host, in WSL, or in Docker,
check whether the browser and dashboard share the same loopback address.
Signed-in builds 3.17.1 and 4.2.0.11320 authenticated a disposable dashboard
in this pane and restored its selected plan and source after a native
Refresh. Desktop connector activation and launcher-click acceptance remain
open.
[ZCode side pane](https://zcode.z.ai/en/docs/ADE-tools) ·
[Browser documentation](https://zcode.z.ai/en/docs/browser-use) ·
[Remote development](https://zcode.z.ai/en/docs/remote-development)

Use the complete loopback URL returned by the service. Read the protected
access key locally and paste it into the dashboard's Connect form. Keep the
key out of URL parameters, conversation transcripts, and screenshots. If the
host browser cannot reach that loopback address, use the system browser on
the machine running the service.

## Add only the dashboard MCP to a ZCode workspace

When the LazyZCode plugin is unavailable in the selected workspace, export
a standalone local stdio entry from the package.

```bash
python3 plugins/lazyzcode/scripts/lazyzcode-mcp-profile.py \
  --mode direct --project-dir "/absolute/path/to/project" \
  --plugin-data "/absolute/path/to/separate-plugin-data" \
  --request-server status-dashboard --format zcode-workspace --dashboard-only
```

The command prints one `mcp.servers` entry and leaves the workspace and
plugin data untouched. The connector lists and accepts only
`dashboard_service`. Omit `--dashboard-only` for the full dashboard server.
Merge the entry into `mcp.servers` in the selected project's
`.zcode/config.json`, preserving the other settings. As soon as this file
defines a server, ZCode stops reading the workspace's `.agents/mcp.json`.
If you rely on servers from that file in ZCode, copy those entries from
`mcpServers` into `mcp.servers` as part of the same edit. Keep the shared
file available to other agents and review any duplicate server names before
saving. When adding a new local folder in Desktop, review the workspace
trust prompt for that exact folder. After adding the workspace, select it
in **Settings → MCP Servers** and review the separate server trust prompt
for the exact dashboard declaration. [ZCode MCP settings](https://zcode.z.ai/en/docs/mcp-services)
Use `/reload` or start a new task to pick up the entry. Use this standalone
entry only when the plugin's own dashboard tool is unavailable, so the
workspace has a single dashboard registration.

If you regenerate the connector after moving the package or changing its
environment, review the new declaration in the workspace's MCP settings.
The bundled 0.18.4 CLI from Desktop 4.2.0 discovered this export and
connected to its one dashboard tool after approval in an isolated
profile. A subsequent declaration change invalidated that approval.

Call `dashboard_service` with `action: open` and the initialized project ID.
ZCode's project registry records its `project_id` in
`.lazyseries/project.json` or, for legacy records, in
`.lazyzcode/project/owner.json`. Then open the returned URL through the
same-machine browser route above. The export and launcher are covered by
local tests. The signed-in ZCode import remains pending.
[MCP configuration load rules](https://zcode.z.ai/en/docs/mcp-services#load-rules) ·
[Workspace MCP settings and trust](https://zcode.z.ai/en/docs/mcp-services) ·
[Reload a task](https://zcode.z.ai/en/docs/commands)

## Acceptance and release gates

- Package: version classification, load/contract checks, relevant adapter regressions and extracted-archive validation.
- Host: record exact client/build/route, verify one command/Skill, roles/hooks as applicable and six project-bound MCP connections. These model-driven tests remain deferred; absent evidence stays pending.
- Release: green CI at the exact PR head, matching 1.4.1 runtime/manifests, self-contained archives and recorded digests. After maintainer authorization, merge the verified head, tag the merged revision, run the gated release workflow and verify the published asset. Keep auto-merge disabled and do not bypass failed gates.

See [platform audit](platform-status-2026-10-30.md) for first-party documentation, build distinctions and known limits; [host capability matrix](../10-host-capability-matrix.md) for route-specific contracts; and [release notes](../../RELEASE_NOTES.md) for the complete combined scope. Historical dated records retain their original version and observations.
