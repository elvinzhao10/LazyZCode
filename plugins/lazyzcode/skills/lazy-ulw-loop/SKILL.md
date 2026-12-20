---
name: lazy-ulw-loop
description: "Verified completion loop for open-ended ZCode tasks. Creates goals with binding success criteria, decomposes into evidence-bound steps, runs until all criteria have proof."
when_to_use: "Use when an open-ended task must loop until every binding success criterion has real-surface proof."
metadata:
  author: LazyZCode
  version: "1.3.0"
---

# ulw-loop

> **Maps to ZCode:** the /lazy-ulw-loop command with goal/evidence bookkeeping in `.lazyzcode/ulw-loop/`.

> **earlier host implementation source:** `local project documentation`

## Purpose

Complete the user's goal in bounded cycles. Keep the requested outcome,
its observable acceptance criteria, and current evidence in the loop
state. Changes may be code, research, documents, data, or operations.

## Trigger Conditions

- User invokes `/lazy-ulw-loop "task" [--completion-promise=TEXT]`
- User says "ulw", "loop this", "keep working until verified"
- Any task where quality requires evidence-backed completion

## Required Context

- Read `.lazyzcode/ulw-loop/<session-id>/goals.json` if resuming
- Read `zcode.md` for project conventions
- Read `.lazyzcode/rules/lazyzcode-verification.md` for evidence standards

## Run the work

1. On resume, read the current goal, decisions, blockers and recent ledger
   entries. Reuse results whose inputs and scope still match.
2. Do clear work directly within the approved scope. A selected
   coordinator-only role delegates implementation. When independent
   outcomes can proceed together, use the host's native worker tools and
   `lazy-collaborate`. Give each worker an outcome, distinct ownership,
   evidence to return and the dependencies it can release. Keep worker,
   time and recursion limits shared across the run.
3. Send relevant evidence and decisions to the affected workers as they
   arrive. Start work as soon as its own prerequisites are accepted. Refill
   free worker slots with ready outcomes. Let a worker propose another branch
   when it finds separable work. Use native nesting within the shared limits,
   or have the lead dispatch on a flat host.
4. Observe the affected outcome and record what changed, the result and its
   evidence. If a prerequisite or decision changes, reopen only affected
   outcomes and their consumers. Retry a recoverable failure with new
   evidence. Escalate a repeated failure or a blocker that requires an
   external change. Pause when the active iteration budget is exhausted.

## Evidence and completion

Check the real entry point when a criterion concerns runtime behavior.
Use primary sources for research, an inspected render for documents,
a tolerance or reconciled total for analysis, and observed state for
operations. The implementation owner can check ordinary work.
Bring in an independent reviewer for material risk or unresolved
ambiguity, or when the user, selected workflow, project or completion
contract requires one. Batch related review questions and reuse accepted
evidence that still matches. Satisfy all applicable final acceptance gates,
close task-owned resources, and record any open criteria. A finished queue
does not establish completion.

## State and recovery

- Store goals in `.lazyzcode/ulw-loop/<session-id>/goals.json` and evidence
  in the same loop's `evidence/` directory. Record changed decisions and
  unresolved prerequisites alongside the relevant outcomes.
- For a managed run, call `scripts/loop/run-cycle.sh <run_id>` with the
  intended project CWD to claim a task and advance the configured iteration
  count. Blocked, failed or exhausted work stops dispatch. Track any
  additional plan-level retry limits in the lead's checkpoints.
- Use `scripts/loop/classify-failure.sh` and `scripts/loop/create-repair-task.sh`
  to record a failure and its repair when needed. Recover from the persisted
  checkpoint after context loss.
- Summarize the verified outcomes, evidence references, changed decisions
  and any blocker. Report the loop as incomplete if a binding criterion
  remains open.

## ZCode-Native Features

- Use native task dispatch or the selected saved workflow when its stages and handoffs fit the goal.
- **State persistence:** Goals and evidence stored in `.lazyzcode/ulw-loop/`
- **Checkpoints:** Periodic state snapshots in `.lazyzcode/runs/<run_id>/checkpoints/`
