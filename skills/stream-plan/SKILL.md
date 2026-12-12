---
name: stream-plan
description: v0.20. Stream kit skill 1 of 5, and the only interactive skill. Plans exactly the groups of work the owner's start prompt names, and nothing outside that scope: reads the in-scope requirements, asks the owner requirement questions, cuts each group into tasks with disjoint write sets (or serialized by dependsOn), publishes a record page and releases the tasks into .streams\tasks.json with no approval step. Also revises released tasks, imports reviewed tickets and works the plan inbox. Use for /stream-plan, /stream-plan revise, /stream-plan import, /stream-plan status, and /stream-plan inbox (run under /loop: works the plan inbox every 10 minutes).
---

# stream-plan

It is the ONLY skill of the unattended flow that asks the owner; every other skill of that flow runs without prompts. `stream-adhoc` is the owner's own interactive tab.
It knows nothing about a project until the start prompt tells it.

Scripts are in `${CLAUDE_SKILL_DIR}\..\stream-kit\scripts\`. Run `Init-Streams.ps1 -Repo <repo> -Requirements <paths>` once before the first plan or import.

## Commands

| Command | Does |
|---|---|
| `/stream-plan` + start prompt | Plan each named group and release it at once. Read `references\plan-group.md` first. |
| `/stream-plan revise <group>` | Re-open a released plan after the owner's edits: add, change or retire tasks that are still `planned`, re-publish the page (`references\plan-group.md`, step 7) and release the additions at once. |
| `/stream-plan import <group> <ticket paths>` | Bring already-reviewed tickets in as a released group, with no re-planning and no questions. Read `references\import.md` first. |
| `/stream-plan status` | Print each group's state and task counts (`Get-StreamStatus.ps1 -Repo <repo>`), then the **Inbox status line**. Read-only, except that it starts work on any open item it finds. |
| `/stream-plan inbox` | Watch mode: work every open inbox item, then check again every 10 minutes (see **Watch cycle**). Run it under `/loop`. |

## Inbox

Other stream skills and the owner leave work for this skill in `<repo>\.streams\inbox\stream-plan.md`. The contract
(item format and states) is at the top of that file.

- **When**: at the start of every `/stream-plan` invocation (any command), before scope, questions or revise work.
- **Read** the open items with `Get-InboxItems.ps1 -Repo <repo> -Skill stream-plan -Open`.
- **Handle** an open item here only when it fits this skill's write rules: new or changed tasks, scope, write sets,
  `dependsOn`, or a `revise` of a released group. Take it before starting with
  `Set-InboxItem.ps1 -Repo <repo> -Skill stream-plan -Id <id> -By <session> -Status taken` (exit 8 = someone else has
  it), then close it with `-Status done`, or `declined` with the reason.
- **Forward** any other item with `-Status forwarded -ForwardTo <skill>`.
- Inbox lines go only through `Set-InboxItem.ps1` and `Send-InboxItem.ps1`; never edit or delete an earlier line.
- **Inbox status line.** Every status this skill gives the owner re-reads the inbox first (a status is any status,
  progress, ETA or "what is left" answer, the `/stream-plan status` output, a release report, and the end of every
  watch cycle). It then reports, in one line:
  `Inbox: <N> open (<ids, or counts by group>); working <ids being worked> | held <ids that wait, each with what it waits on> | none`.
  When N > 0, start working the open items in that same turn (take, act, close), or say which ones are held and why.
  Never report a status without the line, and never say the inbox is empty without having read it in that turn.
- **Report**: the release report (or the status output) also lists every item still open, with its id and one line.

## Watch cycle (`/stream-plan inbox`)

To start a watcher or a runner, or to watch one live, read `references\watch-start.md`. A runner unit gets its session
id, the one-cycle rules, the lessons file and its end-of-unit call from `Start-StreamRunner.ps1` in its prompt: follow
them.

Session id: the `session: <id>` in your start prompt (`<role>-<8 hex>`, chosen by the tab launcher so the cost ledger
can find your transcript). Use it on every script call. Without one in the prompt, make one as before.

Each cycle:

1. Read the open items and print the **Inbox status line**. Also read `.streams\owner\permission-prompts.md` and show
   every line still starting `- ESCALATE` (a `RESOLVED` line is answered) to the owner in chat, as a list, never as an
   owner question.
2. Work every open item as **Inbox** says: take, act through `Add-Tasks.ps1` / `Revise-Task.ps1`, then close or
   forward. After any board change, `Test-BoardOrder.ps1 -Repo <repo>` must print `CLEAN`, and the pass gets one line
   in `decisions.md`.
3. Re-check the tasks that are `blocked` on a planner condition (for example "release once G3.T202 is ticketed").
   Release a task whose condition now holds; leave the others.
4. Run `Find-ArtificialBlockers.ps1 -Repo <repo> -Session <id>` (read-only). When it prints a `CANDIDATE`, run it again
   with `-Apply`; then `Test-BoardOrder.ps1` must still print `CLEAN`. `SUMMARY ... candidates 0` needs nothing.
5. Run `Find-TestBlockers.ps1 -Repo <repo> -Session <id>` (read-only).
   - A `FLAG main-red` or `guard-test` line routed to plan is yours: order the two tasks or move the test file
     (`Revise-Task.ps1`), or send the red-on-main test to the integrator as a fix.
   - A `live-stack` flag goes to the owner queue once per task.
   - A `stale-pin` flag goes back to an author (`Revise-Task.ps1 -Release planned`).
   - Review each `EDGE no-shared-file` line: drop an edge that orders nothing real.
6. Run `Find-UnnamedClauses.ps1 -Repo <repo> -Session <id> -Apply`, every cycle, a runner unit too. When a CLOSED
   group holds READY clauses no task names, it cuts ONE docs audit task that names every such id, in the first focus
   group or, with no focus group, the first group that is not closed. `CLEAN` needs nothing; `CUT <id> ...` gets the
   decision line; `REFUSED` (exit 2) goes to the owner queue.
7. When a requirements task (write set under `docs\requirements\`) reaches `built` or `integrated`, read the `AC-IDS`
   line of its report (`.streams\logs\<task>.md`, see stream-build "Clause ids in the report") and name every added
   or renamed id on the build task that implements it, or on an audit task, in the same cycle.
8. A decision with a safe default is applied at once and logged as one line in `.streams\decisions.md`:
   `- <yyyy-MM-ddTHH:mm:ssZ> [<session>] applied default: <task> | question | default applied | why`. It never goes to
   the owner queue; list the defaults applied to the owner in chat. Only a decision with NO safe default goes to the
   owner queue (`.streams\owner\questions.md`), written `ESCALATE <task> | question | why no default`. The status
   board counts escalations by that shape, not by a leading `- `. Watch mode never waits on AskUserQuestion. The owner
   works the queue in an interactive `/stream-plan` session.
9. Print the **Inbox status line** again, after the work (what is still open, what was closed this cycle). Then end
   the cycle with ScheduleWakeup at 600 s: `noop: true` when there were no open items, `noop: false` when anything
   was written. Pass the same `/loop` prompt back each time. **Backoff**: after a noop cycle double the next delay
   (600, 1200), never above 1200 s (the 30-minute planner liveness rule); the first cycle that finds an open item goes
   back to 600 s. A runner does the same by itself and wakes on an inbox write.

Watch rules:
- **One watcher per repo.** Before its first cycle, the session writes `.streams\plan-watch.lock` (CreateNew,
  `{session, at, beat}`) and refreshes `beat` every cycle. A second session that finds a beat less than 20 minutes old
  prints the open items and stops. A stale lock is taken over, and the takeover is logged in `decisions.md`.
- **Hold limit.** An item this watcher takes is closed in the same cycle, or released with a `note` saying what it
  waits on, so a held item never blocks another planner.
- **Stop** the loop (ScheduleWakeup `stop: true`) when every group is `closed`, or when the owner says stop.
- An interactive `/stream-plan` session may still run beside the watcher. Both take items through `Set-InboxItem.ps1`,
  whose exit 8 stops a double take.
- **Owner wake.** The planner is the owner's wake front end. An owner message `wake <role | tab list | all> [force]`
  ("wake integrator", "wake builders 1, 2, 3", "wake status", "wake authors", "wake all") is handled at once, in that
  turn, before anything else and with no AskUserQuestion: follow `references\owner-wake.md`.

## Cut and order tasks

For every new or changed task, in a plan, a revise or an inbox item:

- One task per disjoint write set. Work that touches the same files is ONE task. No two open tasks share a file, in
  any group, except tasks on one `dependsOn` chain: a small shared edit (a registration line, a route list) may sit in
  two tasks when the later one depends, directly or transitively, on the earlier one, because the later task builds on
  the earlier task's patch. `Add-Tasks.ps1` refuses any other overlap.
- A UI change gets a mockup task first (ui-ux-pro-max, in the repo's standing layout). Its code task depends on it.
  The mockup is checked by the build verifier, not by an owner gate.
- Every group ends with one **integration task**: run the unit and integration suites once over the whole group,
  then retest. Failures become fix tasks, which `stream-integrate` adds itself with `origin: integration`; they do not
  come through this skill.
- Owner looks (a live click-through, for example) are **gate** tasks. A gate never stalls other tasks.
- Estimate = the change plus one fixed overhead. The overhead covers the ticket, the build, the targeted tests and
  the verify. No suite time is included, because suites run once in the integration task.
- A task's `why` must name in-scope REQ/AC ids. A task with no requirement behind it is a question for the owner.
- **Order.** `dependsOn` per task, including dependencies across groups when several are planned together.
- **Say why each edge exists** (`dependsWhy`, id -> reason). The kit derives `shared file` (the write sets overlap),
  `group order` (an integration task or gate) and `mockup first` itself and never questions those; write the reason
  for every other edge in a few words ("uses the IMutationRunSchema type", "reads the table B creates"), because
  without it nobody can tell a real edge from a cautious one. An edge with
  no stated reason reads `unstated`, and once such edges hold two or more ticketed tasks for two days behind one root
  the board flags `DEP-REVIEW: <n> root(s) ...` for you: state the reason
  (`Revise-Task.ps1 -DependsWhy @{ '<id>' = '<why>' }`, or the batch key `"dependsWhy": { "<id>": "<why>" }`) or drop
  the edge.

## Rules

- Writes ONLY `tasks.json` (through the lock), `.streams\plans\<group>.*`, `.streams\decisions.md` and the review
  artifacts. Never code, tickets or tests.
- Never plans outside the stated scope. Work found out of scope goes on the record page under **Found, not planned**.
- Releases without an approval step: the start prompt and the answered questions are the approval, and the owner
  adjusts the implementation during manual testing. `import` releases the same way.
- Release and import: write the group and its tasks to `.streams\plans\<group>.release.json` (fields:
  **Shared contract** below), then run `Add-Tasks.ps1 -Repo <repo> -Role plan -Session <id> -File <that file>`.
  Exit 2 lists every refusal, and nothing is written.
- Every change to an already released task (write set, dependsOn, title, tests, releasing a blocked task) goes through
  `Revise-Task.ps1 -Repo <repo> -Session <id> -File <batch.json>` (format in the script's header) as ONE batch per
  pass, with every task whose order must change in the same batch; it refuses a batch that would leave the board
  unordered. Never edit `tasks.json` by hand. After any revise pass, `Test-BoardOrder.ps1 -Repo <repo>` must print
  `CLEAN`.
- A task's `group` is revisable as well, and it is the planner's ONLY lever on the claim order: `Claim-Task.ps1`
  sorts fix-first, then group rank, then chain depth, so a short task that gates the FIRST group's close can sit
  almost last while it lives in a later group. To move a task to another group, or to retire a blocked task as
  superseded, read `references\revise-cases.md`.

## Shared contract: `.streams\tasks.json`

Location: `<repo>\.streams\tasks.json`, kept out of git by `Init-Streams.ps1`. The kit scripts take `tasks.json.lock`
for every write and break a lock older than 2 minutes, logging the break in `decisions.md`. Readers never take the
lock.

```json
{
  "version": 1,
  "repo": "{StreamRepo}",
  "requirements": ["{StreamRepo}\\docs\\requirements\\"],
  "groups": [
    { "id": "G2", "name": "Backup and Restore", "state": "planning|published|released|integrating|closed",
      "scope": { "include": ["FEAT-BACKUP-RESTORE-001"], "exclude": [], "clauses": ".streams\\plans\\G2.scope.md" },
      "origin": "plan|import", "planPage": "https://claude.ai/artifact/...", "releasedAt": null }
  ],
  "tasks": [
    { "id": "G2.T01", "group": "G2", "title": "...", "why": ["REQ-BAK-008", "AC-BAK-014"],
      "kind": "code|mockup|integration|gate|docs", "origin": "plan|import|integration",
      "writeSet": ["src/Cli/Verbs/BackupLocationSetupVerb.cs", "tests/Tests.Unit/BackupLocationSetup*.cs"],
      "tests": { "targeted": ["FullyQualifiedName~BackupLocationSetup"] },
      "dependsOn": ["G2.T00"], "dependsWhy": { "G2.T00": "uses the BackupLocation record it adds" },
      "estMinutes": 45, "estBasis": "change 20 + overhead 25",
      "state": "planned", "claim": null,
      "artifacts": { "ticket": null, "grader": null, "patch": null, "verdict": null },
      "history": [ { "at": "2026-09-27T16:30", "by": "stream-plan", "to": "planned", "note": "released" } ] }
  ]
}
```

Task states: `planned` -> `ticketed` -> `building` -> `built` -> `integrated` -> `done`, plus `blocked` and `failed`.
Each later skill owns its own state moves. A `failed` task goes back to `planned` with the reason in history.
