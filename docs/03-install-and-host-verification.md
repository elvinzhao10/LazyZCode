# Package delivery

## 2.0.1 installation and upgrade checklist

[Host versions and observed compatibility](reference/host-status-2.0.0.md).

1. Select the supported route for your installed ZCode client. Use official host documentation for account configuration.
2. Select the checksummed versioned archive or immutable published source revision. Keep the previous package and its receipt for recovery.
3. Follow the durable lifecycle and native plugin or connector instructions below for the selected host. Keep existing user configuration and project records.
4. Start a fresh native session. Confirm the expected plugin or MCP connector is available. Open a disposable plan in the host browser using the returned local dashboard URL and access key.
5. Confirm project identity and one real workflow. Package readiness, live connector discovery, hosted execution and native browser rendering are separate observations.

### Install the versioned archive

The [v2.0.1 release page](https://github.com/elvinzhao10/LazyZCode/releases/tag/v2.0.1) provides immutable assets once published. Download `lazyzcode-v2.0.1.tar.gz` and `SHA256SUMS` from that release. Verify the archive entry in `SHA256SUMS` before extracting or installing. The commands below use the local host installation path; keep the extracted directory or package prefix while referenced. Use a disposable workspace/profile for initial acceptance. The durable GitHub-pinned lifecycle is described separately below.

Extract the verified marketplace archive into a retained directory. From an isolated ZCode CLI profile:

```sh
zcode plugins marketplace add "/absolute/path/to/extracted-release"
zcode plugins install lazyzcode@lazyzcode
zcode plugins list --json
```

The desktop-bundled 0.18.4 CLI accepted and listed the local 2.0.0 plugin. If the CLI is not on PATH, follow the desktop local-marketplace setup below. A fresh workspace is still needed to confirm native plugin discovery.

After installation, inspect the exact plugin or connector in the selected host, open a local dashboard on a sample workspace, and reload it. Use the corresponding host uninstall/remove operation to leave the disposable profile clean, and retain the previous archive for rollback.




This page explains the deployment boundary in code terms. A plugin package contains files a host may load; it does not contain the host's marketplace registry, session state, or connector process table.

## Native route and host readiness

LazyZCode is prepared as a native ZCode plugin: `plugins/lazyzcode/`
carries `.zcode-plugin/plugin.json`, and the marketplace root
`plugins/marketplace.json` lists it for local installs, while the repository-root
`marketplace.json` enables adding the public GitHub URL. The current package
version is v2.0.1; fresh native-host acceptance remains pending. The supported route IDs
are `zcode-marketplace` (the full-plugin route) and `manual-skills-mcp-fallback` (recovery only, mutually exclusive
with a full-plugin route in the same project). v2 records native mode as
`invoke-documented`, `observe-only`, `descriptor-only`, or `unavailable`;
public label as `documented-tested`, `documented-untested`,
`observed-build-specific`, or `unavailable`; and evidence scope as `package`,
`probe`, or `current-session`. Package readiness does not prove a live host.

Automatic workflow selection uses task risk and complexity to select the
smallest sufficient existing workflow. Before a fresh host observation, this is
only a selection record; it does not prove a workflow loaded or dispatched.

## Durable lifecycle

After the official tag is published, select `https://github.com/elvinzhao10/LazyZCode/tree/v2.0.1` as the verified source revision for onboarding or update. Preserve the previous version and its receipts. Use the matching native host route. The local archive procedure above does not create a durable source lifecycle receipt.

Prerequisites are **Node.js LTS 24 (recommended) or 22 (supported alternative)**
and **Git**; the lifecycle also accepts Node.js LTS 20 for compatibility (the
lifecycle CLI
and the plugin's MCP launchers are local processes). Bootstrap `onboard`
only from `https://github.com/elvinzhao10/LazyZCode.git`. After promotion use
`node "<install-root>/LazyZCode/launcher.js"` for `update`, `status`, and
plan-first `offboard`. The exact tree is
`LazyZCode/{active.json,launcher.js,releases/,receipts/,rollback/,staging/,locks/}`;
the bootstrap checkout may be deleted.

Default install roots are `~/Library/Application Support/LazySeries` on macOS,
`${XDG_DATA_HOME:-~/.local/share}/lazyseries` on Linux, and
`%LOCALAPPDATA%\LazySeries` on Windows. A moved same-version ref requires
`--confirm-revision <full-sha>`. A stale Node runtime requires scoped
offboard/re-onboard, not receipt edits. Platform paths are package behavior,
not host proof: **HOST READINESS: PENDING** until current observation.

## ZCode plugin marketplace install (primary route)

**Recommended first step:** run the native onboarding script from the
repository root:

```bash
bash scripts/install.sh
```

It verifies Node.js LTS 20+ and Git, checks both marketplace layouts (single
`lazyzcode` entry, version agreement with the plugin manifest), runs
`scripts/lazyzcode-load-check.sh` and `scripts/lazyzcode-plugin-doctor.sh`
(host=package), prints the exact UI steps below with the GitHub repository URL
(copied to the clipboard on macOS) and local market root, and — with
`--project <absolute-project-root>` — additionally runs the durable lifecycle
onboard. It performs no network calls in its package checks, never edits host
configuration, and ends with `PACKAGE READINESS: full` plus
`HOST READINESS: PENDING`. Inside ZCode, the `/lazy-onboard`, `/lazy-update`,
and `/lazy-offboard` commands guide the same flows interactively.

The manual UI walkthrough remains canonical:

Install LazyZCode through ZCode's plugin UI:

1. Open a workspace in ZCode, then open **Settings → Plugins**.
2. Click **Create → Add marketplace** and enter the public repository URL
   `https://github.com/elvinzhao10/LazyZCode`. For a local checkout, choose
   the directory containing the local marketplace manifest: `<repo>/plugins`,
   not the nested `plugins/lazyzcode/` plugin directory.
3. Switch to the **Personal** tab, open the marketplace's `lazyzcode` plugin
   card, and click **Install**. Installed plugins are enabled by default.
4. Prerequisites for the local launchers: **Node.js LTS 24 (recommended) or
   22 (supported alternative)** — the lifecycle also accepts Node.js LTS 20
   for compatibility — and **Git** on `PATH`. Enabling the plugin grants it
   code-execution trust.

During development you can validate the package without installing:

```bash
zcode plugins validate plugins/lazyzcode
```

That CLI check is a package/manifest validation, not an install and not host
proof.

**Update flow:** bump the `version` in
`plugins/lazyzcode/.zcode-plugin/plugin.json` and the matching
root `marketplace.json` and `plugins/marketplace.json` entries, then in ZCode open the marketplace
**gear → Refresh**, open the plugin details, and click **Update** when
offered. Source edits are not hot reload; a catalog refresh is not a plugin
update.

**Removal flow:** **Settings → Plugins → Manage installed → lazyzcode →
Uninstall** (or flip the enable/disable toggle for a reversible pause). See
[Safe removal](08-safe-removal.md) for the receipt-scoped protocol.

## Host onboarding

Open or link the durable release selected by `status` in ZCode, give the agent
`https://github.com/elvinzhao10/LazyZCode`, and type `onboard`. The agent runs
safe package checks and reports package readiness separately from host
readiness. Before a marketplace, plugin, Skills, connector, or credential
change it asks for approval, then gives one exact action and waits. After the
response it inspects the host; any reload/new-session step is separate.
Observation happens in a **fresh session**: one real skill/command plus every
expected MCP connection. If host inspection is unavailable, a user-pasted
verbatim status or screenshot is observed evidence; otherwise **HOST
READINESS: PENDING**.

Route status is explicit: the plugin marketplace route (`zcode-marketplace`)
is the **default full-plugin route**. The `manual-skills-mcp-fallback` is
recovery only. Package checks never upgrade any route to host proof.

## Copyable versus observed state

`plugins/lazyzcode/` can be copied and checked in isolation. `scripts/lazyzcode-load-check.sh` inspects the selected package root, manifests, inventories, declarations, executable scripts, and tooling contract. `scripts/lazyzcode-plugin-doctor.sh` adds health diagnostics. Neither script asks a host to install a plugin or open an MCP connection.

The host is a second runtime. ZCode chooses how plugins are discovered, when
hooks receive events, and when MCP launchers are spawned. The package models
that with declarations and tests; it deliberately does not scan or mutate
host-owned paths to infer success.

## Two evidence channels

```mermaid
flowchart LR
    Copy["copied package"] --> Check["load-check / doctor"] --> Ready["package readiness"]
    Host["ZCode"] --> Session["new/reloaded session"] --> Live["observed integration"]
    Ready -. does not imply .-> Live
```

The first channel supports claims about package contents. The second supports claims about host loading. Keeping the channels separate is what lets uninstall be safe: package removal cannot guess where a host stored marketplace or connector data.

## Delivery surfaces

The **full plugin route** uses the ZCode plugin marketplace flow above. The
plugin manifest declares 19 skills, 20 commands, 13 agents, 7 hook events,
and 6 MCP server declarations; ZCode mounts skills via the Skill tool,
commands as slash menu entries (`/lazy-ulw-plan`, `/lazy-start-work`, ...),
agents through the Agent dispatcher, hooks automatically on 7 events, and MCP
servers automatically from the plugin `.mcp.json`.

The recovery-only **`manual-skills-mcp-fallback`** imports
`plugins/lazyzcode/skills/` only and adds six manual local MCP connectors; it
excludes commands, agents, and hooks. Full plugin/manual coexistence is
unsupported: stop the session, remove only old LazyZCode entries through the
host UI, choose one route, start a new session, and verify it.

### Read-only preflight

Never inspect or mutate private ZCode registries or configuration by hand.
This package preflight remains read-only:

```bash
bash plugins/lazyzcode/scripts/lazyzcode-zcode-preparation-check.sh \
  --project-dir "<absolute-project-root>"
```

It prints `HOST_PREPARATION=not-applied`, `HOST_MUTATION=none`, and
`HOST_READINESS=pending`; `--apply` refuses.

Automated package verification is defined by the product CI workflows (Ubuntu
and macOS jobs). Supplied host observations are historical macOS reports; they
do not establish a current native host session. A host that has not been
observed in a fresh session remains **HOST READINESS: PENDING** regardless of
package evidence.
The fallback's exact non-mutating six-entry JSON — with absolute
release-local `server.sh` arguments, `cwd`, `CWD`, and `CLAUDE_PROJECT_DIR`
set to the consumer project — is in
[Host routes](reference/host-routes.md#manual-connector-specification).

The detailed host adapters are in [Host capability matrix](10-host-capability-matrix.md)
and [Host routes](reference/host-routes.md).
