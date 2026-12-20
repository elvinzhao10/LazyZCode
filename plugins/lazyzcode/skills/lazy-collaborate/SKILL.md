---
name: lazy-collaborate
description: "Coordinate a swarm on work that splits into independent deliverables. Use for explicit team or swarm requests and cross-dependent parallel work that benefits from worker handoffs."
when_to_use: "Use when the user requests a swarm or team, or when independent work needs worker-to-worker handoffs."
---

# Collaborate on parallel work

Choose direct work, parallel tools, a small split, or a native team/workflow
based on ready outcomes, dependency depth, shared writes, and overhead. Honor
the requested workflow. Give workers the outcome, owned scope, dependencies,
relevant references, and the smallest check that proves their result. Let
them choose methods and repair within scope. Isolate overlapping writes.

1. **Size and refill the team.** Start independent outcomes together and
   expand when distinct work is ready. Group short related checks with an
   owner who has the context. Prioritize prerequisites. On hosts that release
   results only at batch end, keep fast prerequisites out of slow unrelated
   batches. Refill freed slots, split newly independent work, or reduce
   delegation when integration costs dominate.
2. **Delegate within one budget.** Share active-worker, total-spawn, time,
   and depth limits. A branch can work locally or delegate distinct child
   outcomes where the host permits it. The branch owns its join. On flat
   hosts, propose child work for the lead to dispatch. Use host controls
   for scheduling and avoid shell-launching agents to simulate nesting.
3. **Send handoffs to the affected owner.** Use native peer messages when
   exposed to the sender and lead relays otherwise. Peer messaging and
   nesting are separate capabilities. Address the actual consumer once.
   Use its result or artifact as receipt; retry only a missing or rejected
   handoff after native settlement. Share decision-changing updates in this form:

   ```text
   REF: brief.md@v3, scope section
   STATE: region A confirmed, region B unresolved
   NEXT: update the summary for region A
   ```

   Include decision-changing constraints. The lead can join accepted values
   directly when synthesis is trivial. Delegate substantial dependent work;
   pass accepted inputs with literal source IDs and locations; reread only missing or disputed facts.
   Confirm the previous writer stopped before transferring ownership.
4. **Accept current results.** Check artifact identity, input revisions,
   scope, and the focused check and result before releasing dependents.
   Record changing owners, results, and unresolved issues in the existing
   plan or board. On revision, mark only affected consumers and joins stale.
   Resume their owners with the changed inputs and retain independent
   accepted results. A late result for an old revision stays stale.
   For a linked dashboard plan, give one authorized writer the changed
   facts and evidence references. Refresh the user-visible canvas when a
   decision, dependency or verified result changes. Use the native visualization
   tool for a single titled widget when exposed; its saved receipt is sufficient.
5. **Check what matters.** Match the check to the output: behavior for code,
   units and tolerances for engineering, source support for research, brief
   and rendering for writing, totals and unmatched IDs for reconciliation,
   or state and handoff for operations. For calculations or builds, include a boundary case derived from the brief, independent of the implementation. Record provenance. Add
   wider checks when required by the project, a disputed fact, a failure,
   material risk, or a release milestone. Give each routine result one
   useful acceptance check without assigning an automatic reviewer.
6. **Close or resume cleanly.** Stop dispatch at acceptance or the shared
   limit and report outstanding work. Wait on native events; a timeout,
   acknowledgment, or appearing file does not establish completion.
   After restart verify retained results and native worker state before
   retrying side effects. Close task-owned workers, sessions, and apps.

## Native route

Use native Dynamic Workflows for wide batches or fixed phase joins when the selected setting permits. `/workflow` is explicit opt-in in On command mode; Always on can start automatically; Off falls back to ordinary Agents. Respect confirmation and choose concurrency from ready work and the configured limit (automatic host default is 4–16 by CPU). Give each phase compact accepted artifact references and use economical worker models where appropriate. Workflow subagents cannot launch new workflows; queue new independent work in a later phase or return a split to the primary. Keep native Stop/Resume ownership; completed steps persist, live concurrency changes apply immediately, model changes restart remaining work. If paused by quota/authentication or auto-continue disabled, preserve completed steps and await native resume.

For small splits choose `Explore` for read-only source research, use parallel foreground Agents when all inputs gate the next step, or background Agents if independent work can progress. Native background results arrive automatically. Primary can relay a ready result once with `SendMessage` to an existing dependent worker where exposed; tested general-purpose children lack direct messaging and cannot spawn children, so new splits return to the lead. No synthetic nesting. Use the native background task or run stop controls when available; wait for actual settlement. Start a fresh session or use documented `/reload` for agent definition changes; start fresh when workers need newly connected MCP servers.

[ZCode Dynamic Workflows](https://zcode.z.ai/en/docs/workflow) · [Subagents](https://zcode.z.ai/en/docs/subagents) · [Release changes](https://zcode.z.ai/en/changelog)
