---
name: stream-kit
description: Overview and shared scripts of the stream kit. The kit has five one-role skills (stream-plan, stream-author, stream-build, stream-integrate, stream-status) plus a supervisor (stream-coordinator) and an interactive ad-hoc role (stream-adhoc), each running in its own session and coordinating only through <repo>\.streams\tasks.json. Use to learn how the kit fits together, to start the streams on a repo, to work the kit's own inbox of script and contract bugs (/stream-kit inbox), or to run the kit self-tests (/stream-kit test).
---

# stream-kit

Operator guide (order, session counts, owner queue): `stream-howto.md` in this folder.

## The roles

| Skill | Session | Moves tasks | Prompts the owner |
|---|---|---|---|
| `/stream-plan` | on demand | creates `planned` tasks (or `ticketed` on import) | yes, the only one |
| `/loop /stream-author` | 1..N | `planned` -> `ticketed` | no |
| `/loop /stream-build` | 1..N | `ticketed` -> `building` -> `built` | no |
| `/loop /stream-integrate` | exactly 1 | `built` -> `integrated` -> `done`, fix tasks, group close | no (gates arrive as a command) |
| `/loop 15m /stream-status` | 1 | breaks stale claims only | no |
| `/loop 10m /stream-kit inbox` | 1 | none: works the kit inbox (script and contract bugs) every 10 min | no |
| `/loop 20m /stream-coordinator` | 1 | none of its own: works the kit inbox, stands in for plan when no planner is live, salvages stalled work, fixes kit-caused stalls | only owner-only decisions (a notification) |
| `/stream-adhoc` (`addStreamTab -Role Adhoc`) | 0..1, interactive | none: carries one owner request from requirement to commit, in closed groups only; future-group work goes to stream-plan as a requirement plus an inbox item | yes: requirement and mockup approval, every decision |

The flow for each group:
1. The plan releases the group.
2. Authors ticket its tasks while builders build the ones already ticketed.
3. The integrator applies each verified patch to the dirty main tree as soon as it is built.
4. When the whole group is integrated, the integrator runs the suites once, then fix tasks, then one more run.
5. The group closes when that run is green and its gates have passed.

stream-integrate commits each patch once its grader passes on main. The one other committer is stream-adhoc, and only
through `Commit-AdhocChange.ps1`, which holds the integrator's drain lock and the main-tree lock from apply to commit.
Nothing branches, and only stream-adhoc removes a worktree (its own, on the owner's yes).

## Starting a repo

1. `/stream-plan` with a start prompt that names the repo, the requirements and the groups. It releases the tasks straight away (no approval step).
2. Open the sessions: at least one author and one builder, one integrator, one status and one coordinator. Pre-approve the kit's shell commands for every session: a session waiting on an approval prompt looks dead.
3. Preferred: authors, builders, the integrator, kit, coordinator and status run as **fresh-context runners**, one new session per unit. The integrator, kit and coordinator launch a unit only when the runner's script gate finds work, and status is a PowerShell tick with a Claude unit only for its own inbox, so an idle tab costs no tokens. The planner runs as **one long interactive session** under its `/loop`, so the owner can work with it, with the `stream-compact` mod (`mods\stream-compact`, `--plugin-dir`) compacting the session after a turn once context fill reaches `STREAM_COMPACT_PCT` (35). The owner's pwsh profile opens both kinds (`addStreams`, `addStreamTab`). A runner can still run any role: `pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Start-StreamRunner.ps1" -Repo {StreamRepo} -Role <role>` once per session in its own terminal. `<role>` is author, build, integrate, plan, status, kit or coordinator.
   - **The owner sets the focus and the models in `.streams\config.json`** (written with empty fields by the first runner that finds it missing).
   - Stop one role with `.streams\runners\STOP-<role>`, or every runner with `.streams\runners\STOP`. The runner checks between sessions, so a live session is never killed.
   - Runner state is in `.streams\runners\<runner>.json`, and one JSON result per session is in `.streams\logs\runner\`.

## Shared scripts (`scripts\`, PowerShell 7)

Each reference below gives, per script, its parameters, who uses it, what it does and prints, its exit codes and its refusal words. Read a reference only in the case its line names.

- `references\runner.md`: before starting, stopping, waking or diagnosing a runner, editing `.streams\config.json` (focus, models), or working on `Start-StreamRunner.ps1`, `Wake-StreamRunner.ps1`, `Add-Lesson.ps1` or the mods `mods\stream-unit\` and `mods\stream-compact\`. It holds the launch modes, pre-staged units, every role's gate, the status tick and the one-planner rule.
- `references\scripts-tasks.md`: before calling, changing or explaining `Init-Streams.ps1`, `Add-Tasks.ps1`, `Claim-Task.ps1`, `Update-Task.ps1`, `Revise-Task.ps1`, `Test-BoardOrder.ps1`, `Find-ArtificialBlockers.ps1`, `Find-TestBlockers.ps1` or `Find-UnnamedClauses.ps1`.
- `references\scripts-build.md`: the same for `New-TaskWorktree.ps1`, `Remove-TaskWorktree.ps1`, `Export-TaskPatch.ps1`, `Restore-TaskPatch.ps1`, `Invoke-Grader.ps1` and `Test-GraderPortability.ps1`.
- `references\scripts-integrate.md`: the same for `Integrate-Patch.ps1`, `Enter-Integrator.ps1`, `Invoke-IntegratorRun.ps1`, `Commit-AdhocChange.ps1` and `Activate-Group.ps1`.
- `references\scripts-suites.md`: the same for `New-SuiteSnapshot.ps1`, `Start-SuiteRun.ps1`, `Add-SuiteRunGroup.ps1`, `Invoke-SuiteLegs.ps1`, `Export-SuiteResults.ps1`, `Invoke-Retest.ps1`, `Register-SuiteFailures.ps1`, `Test-GroupClose.ps1`, `Close-Group.ps1`, `Register-NightlySuite.ps1` and `Invoke-NightlySuite.ps1`.
- `references\scripts-status.md`: the same for `Invoke-Watchdog.ps1`, `Get-StreamStatus.ps1`, `Build-StatusPage.ps1`, `Set-OwnerSeen.ps1`, `Get-StreamCost.ps1`, `Build-CostPage.ps1`, `cost-prices.json`, `Build-PriorityPage.ps1`, `Archive-TaskHistory.ps1`, `Compress-StreamInboxes.ps1` and `Prune-SuiteRuns.ps1`.
- `references\scripts-inbox.md`: the same for `Send-InboxItem.ps1`, `Send-OwnerAnswer.ps1`, `Apply-OwnerAnswer.ps1`, `Get-InboxItems.ps1` and `Set-InboxItem.ps1`.

`lib\Streams.ps1` holds the lock (a lock file older than 120 s is broken only when it can be deleted: a live holder keeps it open, so a slow holder is waited for, never spun on), appends that wait out a sharing violation for 15 s (`STREAM_APPEND_WAIT_SECONDS`), atomic writes, the state-transition table, the claim liveness limits, the focus rule (`Get-FocusGroups`, `Get-FocusSet`) and the shared selector `Get-Claimable`. `lib\Cost.ps1` holds price resolution and the transcript reader. `lib\Activation.ps1` holds the group set, ticket time and milestones; `lib\Suites.ps1` the run records, retest filter terms, owner lookup and flaky record.
`lib\Board.ps1` holds the board ordering rules (`Get-BoardProblems`). `lib\Recovery.ps1` holds grader identity, patch paths, content comparison and the since time. `lib\Inbox.ps1` holds the
inbox parser, the per-file lock and the role limits. `inbox-template.md` is the header every inbox starts with.

## Inboxes

Every role has an inbox, `<repo>\.streams\inbox\<skill>.md`. The six are `stream-plan`, `stream-author`,
`stream-build`, `stream-integrate`, `stream-status` and `stream-kit`. A seventh, `owner-answers`, holds the owner's answers (`Send-OwnerAnswer.ps1`), which the coordinator applies (`Apply-OwnerAnswer.ps1`). Evidence files go in `.streams\inbox\evidence\`.
- Any session or the owner files work or a bug for another role with `Send-InboxItem.ps1`.
- Guidance meant for the future holder of a named task goes into THAT TASK with `Update-Task.ps1 -Note`, never into an inbox. The inbox delivers one way - a role takes an open item - so a request that only a later holder can act on waits in the wrong place. Reserve an inbox for work a role can take now.
- A request to work ONE NAMED TASK is deliverable: `Claim-Task.ps1 -Task <id>` claims that task when it passes the same gates the sort applies, so "ticket this one next" can be finished rather than only agreed to. Two things still belong in the task instead: guidance for whoever holds it next, and anything that needs no claim.
- Each looping role works the oldest open item at the start of its cycle, within its own write rules, and forwards the
  rest.
- The contract is the header of each file (from `inbox-template.md`): append-only lines, the status is the last line,
  and every line goes through the scripts.
- The lock-checked `taken` is what stops two sessions working one item; a line appended by hand skips that check.
- `stream-status` counts open items per inbox and flags any that sit past their role's limit.

## `/stream-kit inbox`

The kit inbox is worked by one looping session, the kit maintainer: start it with `/loop 10m /stream-kit inbox
repo: <repo>`. Every 10 minutes it lists the open items and works each one; a tick with no open item does nothing
else. Session id: the `session: <id>` in your start prompt (`<role>-<8 hex>`, chosen by the tab launcher so the cost ledger can find your transcript). Use it on every script call. Without one in the prompt, make one. A coordinator works this inbox too; the lock-checked `taken` line stops two sessions working one item.
1. `Get-InboxItems.ps1 -Skill stream-kit -Open`, oldest first. Take each item with `Set-InboxItem.ps1 -Status taken`.
2. Copy the live `scripts\` folder to a stage at `{ScratchRoot}\streams\<repo>\kit-<item>-stage`. Make the change there, on top of the current live files. Never
   copy an older proposal over them.
3. Run both self-tests on the stage. Both `RESULT` lines must read `fails=0`.
4. Re-read each live file and check it still matches the stage's starting copy (another session may have edited it).
   Then publish every changed file with `{ClaudeHome}\bin\Publish-KitFile.ps1 -RelativePath "skills\stream-kit\<path>"
   -Source <stage file> -BaseHash <SHA-256 of the file you staged from, or NEW>` (it writes to `{AIWorkRoot}` and
   hash-checks the write), and run `/machine-config apply`. With `-BaseHash` the publish REFUSES (`DRIFT-REFUSED`, exit
   3, nothing written) when the corpus copy is no longer your base: another session changed it, possibly with a change
   that is published but not yet installed, so the installed copy you staged from is not what you would overwrite. On
   a refusal: stop, `git merge-file` your change onto the current corpus file, re-run both suites, publish with the new
   base. Never copy over drift, even after reporting it.
5. A change to a role's contract goes into that role's `SKILL.md` the same way, with its version bumped.
6. Close each item with `done` (what changed, and the test results) or `declined` (why).
7. Report on EVERY tick, an idle one too. Check the kit inbox (`-Open`) and this session's
   own notifications. Then report: the number of open items; each item this session holds, with its step (staged,
   suites running, publishing); and what the session is working on now, or `idle`. A tick that reports nothing cannot
   be told apart from a dead session.
   Notifications are optional. `ReadNotifications` exists only in some Claude Code builds and sessions. If it is listed as a deferred tool, load it with `ToolSearch` (`select:ReadNotifications`)
   and call it. If no such tool exists, skip the check and write `notifications: n/a` in the report. A missing tool is
   not an error, not a blocker and not a kit inbox item: never ask the owner to fix it, and never repeat it as a
   complaint on later ticks. The kit inbox is the channel that matters.

## `/stream-kit test`

Run `pwsh -NoProfile -File <this skill>\scripts\Test-StreamKit.ps1` and `...\Test-StreamKitRecovery.ps1`, and report both `RESULT` lines.
`Test-StreamKit.ps1` (owner) is the end-to-end self-test against a throwaway repo. `Test-StreamKitRecovery.ps1` (owner) is the self-test of the recovery paths and inboxes: grader identity, suspect vs defect, kept-patch reuse, the inbox take-guard, late fix tasks, grader portability, widening, status liveness, patch deletions, environment retry, the main-grader lock, claim order and plan revisions, and the cost ledger and page.
The recovery suite takes about 40 minutes. While iterating on one area, run only its sections: `-List` prints the
section headers, and `-Only '^74\.,^112\.'` (comma-separated regexes matched against the header text, one argument)
runs the setup, those sections and the cleanup. A section that reuses an earlier section's repo needs that section
named too.

## Editing `scripts\` outside a kit inbox item

Steps 2 to 4 of `/stream-kit inbox` are the procedure for changing a shared script, and they bind **every** session
that writes anything under `scripts\` or into a role's `SKILL.md` — not only a session working a kit inbox item.
Stage a copy, keep the untouched live files as the base, show any new self-test case RED on the base, get
`RESULT fails=0` from both suites on the stage, re-check the live files against the base for drift, then install once.

There is no lock on that folder. A live edit is invisible to every other session until its next command fails, and
each script is step 1 of a role's cycle, so a script that throws stops all six roles at once.

If you are mid-iteration on an improvement, iterate on the stage and install once.
