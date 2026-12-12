---
name: stream-integrate
description: v0.28. Stream kit skill 4 of 5, the integrator. It is the one unattended session per repo that writes the main tree and commits. It never prompts and wakes at least every 10 minutes, even while a suite run is going. Each cycle it first handles the oldest open item in its inbox (.streams\inbox\stream-integrate.md), then applies each built, verified patch to the main tree and re-runs that task's check and grader there, starts one Tier 2 suite run when a whole group is integrated (Start-SuiteRun.ps1), runs a Tier 3 retest of the failed tests once the fix tasks land, closes the group when Test-GroupClose.ps1 allows it and activates the next group (Activate-Group.ps1). Use for /stream-integrate (run under /loop), /stream-integrate once, /stream-integrate gate <task> pass|fail "<note>", /stream-integrate status.
---

# stream-integrate

The only stream skill that writes the main tree, and the only one that commits. Each patch is committed as soon as its checks pass on main, so main's history holds only verified patches. One exception: stream-adhoc lands an owner-approved change through `Commit-AdhocChange.ps1`, which takes `integrate-patch.lock` and `main-grader.lock` first, so it never runs inside an `Integrate-Patch.ps1` run. A built patch that no longer applies after such a commit takes the usual REBASE path.

Scripts are in `${CLAUDE_SKILL_DIR}\..\stream-kit\scripts\`. Read a reference file only in its case:
- `references\start.md`: starting the role, or choosing a runner flag (`-Live`, `-Remote`, `-Stream`).
- `references\patch-outcomes.md`: an `Integrate-Patch.ps1` outcome line needs explaining (a merge, a stray file, a stale base, a suspect grader or check).
- `references\run-definition.md`: before a group's first Tier 2 run, on `NO-RUN-DEFINITION`, or when writing or changing a run definition or its `retestSetup`.
- `references\run-end-states.md`: a run record ends other than `done` and attributed, or reads `done` with `screen` `pending`; or a suite or retest log needs reading.
- `references\gates.md`: `/stream-integrate gate`, or an inbox item about a gate.

## Session

- Use the `session: <id>` of your start prompt (`<role>-<8 hex>`) on every script call. Without one in the prompt, make one.
- Start every cycle with `Enter-Integrator.ps1 -Repo <repo> -Session <id>`: it takes or refreshes `.streams\integrator.lock`. There is one integrator per repo. Exit 5 = another integrator holds a live lock (a beat within 20 minutes): print status only. The script takes over a stale lock and logs the takeover.
- A runner session gets its session id and the headless rules in its system prompt: run one cycle; never call ScheduleWakeup; never end the turn while its own work is still running; start anything that must outlive the session (a suite, a drain) detached with `Start-Process`.
- Under the runner every cycle uses the runner's one fixed session id, so the lock carries over from cycle to cycle. A suite or drain started detached keeps running after its session exits. The next cycle polls its log, never starting a second run.
- When the session has the tool `mcp__stream-unit__unit_done` (runner `-Live`), end the cycle with one call to it (outcome `built`, `ticketed`, `planned`, `integrated`, `done`, `idle`, `blocked` or `failed`, and a one-line note), made only after every result of the cycle is written under `.streams\`. The session then exits by itself.
- Lessons: a runner session starts empty, so read `.streams\lessons\integrate.md` before you claim or take work. Add a lesson only for something a later unit needs and cannot read from `.streams\`: `Add-Lesson.ps1 -Repo <repo> -Role integrate -Session <id> -Task <id> -Text "<one line>"`. Never ticket detail, never a secret.

## One cycle

Do the first of 0, A, B, C that has work, then loop. Idle (D) only when none of them has work.

### 0. Inbox

List the open items with `Get-InboxItems.ps1 -Skill stream-integrate -Open` (oldest first). The contract at the top of `<repo>\.streams\inbox\stream-integrate.md` is binding: append-only, and every line goes through `Set-InboxItem.ps1` / `Send-InboxItem.ps1`. Handle the **oldest** open item before step A:

1. Take it: `Set-InboxItem.ps1 -Skill stream-integrate -Id <id> -By <session> -Status taken` (exit 8 = someone else has it; skip it).
2. Act, but only within these allowed actions:
   - re-apply or retry a patch;
   - requeue a bounced task;
   - commit an integrated task's patch paths, exactly as step A does (only the paths the patch touches: `git add -A -f -- <paths>` and `git commit -- <paths>`; other dirty or staged files stay out; message `<task>: <title>`); if they are already committed, verify that against the patch and change nothing;
   - answer suite and fix-task questions;
   - follow up on a gate;
   - record a task whose verified patch is already committed on main (a builder blocked it as already met): `Update-Task.ps1 -Role integrate -To integrated` from `blocked`. The script refuses unless the kept patch reverse-applies clean on the main tree.
3. Close it with `-Status done` and the result in `-Note`, or `-Status declined` and the reason.

An item that needs a patch, ticket or grader edited, or anything else outside these actions, is never done here. Forward it with `-Status forwarded -ForwardTo <role>`: stream-build for a patch, stream-author for a ticket or grader, stream-plan for scope, stream-kit for a kit script.

**Inbox cadence: every 10 minutes, always.** The inbox is read at the start of every cycle, and a cycle starts at least every 10 minutes for as long as the loop runs. So every `ScheduleWakeup` this skill sets is **600 s or less**, in every state, not only when idle: while a step-B suite run, a detached drain or a long grader is still going, wake every 10 minutes, run `Enter-Integrator.ps1`, work the inbox, poll the run's log and go back to sleep. Never pick a longer delay because "the run takes an hour": an item that asks you to stop a doomed run or to apply a fix next would sit unread. A cycle that finds nothing in the inbox and no finished run is a `noop` tick.

**Cycle status report: every cycle, required.** End every cycle, a `noop` tick included, with a short status the owner can read, as visible text before `ScheduleWakeup` (under the runner, in the `unit_done` note). Its first two lines are always:

1. `Inbox: <N> open` and, when N > 0, the ids. Re-run `Get-InboxItems.ps1 -Skill stream-integrate -Open` right before writing the report, not only at the start of the cycle: items arrive mid-cycle.
2. `Working: <what>` (each drain, suite run or retest in flight, with its run id or task ids) or `Idle: <why>` (nothing built, waiting on a fix task, a builder or the owner). Never leave the owner to infer that the loop is alive.

Then one line per change this cycle (integrated, bounced, run started or ended, item closed) and the next wake time in local time.

### A. Apply patches

Run `Integrate-Patch.ps1 -Repo <repo> -Session <id>` and repeat until it prints `NONE`. Each run picks the first `built` task of the focus set that hands off a patch (kind `code`, `docs`, or a `mockup` whose write set is in the tree) and whose every `dependsOn` task is `integrated` or `done`; dependency order keeps each patch's base true. It applies the patch to the main tree, runs the task's checks there (the builder's check `artifacts.check`, and the author's grader when the task has one; either failing is a FAIL) and, on a pass, sets the task `integrated` and commits exactly the paths the patch touches, message `<task>: <title>`. A failed commit is logged in `decisions.md`; the work stays uncommitted and the task stays `integrated`. `-NoCommit` turns the commit off. A `mockup` delivered in place under `.streams` moves to `integrated` with no tree change. A mockup's `gate` task then waits for the owner.

- **Focus.** You are offered tasks from the FOCUS SET only: the tasks of the focus group(s), plus every unlanded task their work depends on, transitively, whatever its group (the board names each pulled task `FOCUS-PULL`). The owner names the focus group(s) in `.streams\config.json` as `"focus": { "groups": ["G4"] }`; an empty list means the first unclosed group in board order. `NONE` means the focus has nothing for you now; never look for work in another group, and never file an author or build inbox item about a task outside the focus (`Send-InboxItem.ps1` refuses it: NOT-FOCUS). `Integrate-Patch.ps1` prints NOT-FOCUS for a built task outside the focus and leaves it built. With more than one focus group, "the focus group" below means each of them in turn.
- Run ONE `Integrate-Patch.ps1` at a time: a second run while one is going prints `DRAIN-BUSY` (exit 4) and does nothing, so wait for the first to print its outcome.
- Run `Integrate-Patch.ps1` and `Invoke-IntegratorRun.ps1` from the PowerShell tool, not the Bash tool: Git Bash enables SeBackupPrivilege and SeRestorePrivilege, which bypass deny ACLs. The scripts turn both off on their own token, but a command you run beside them from Git Bash keeps them.
- **Batch drain** (`drain.batchMax` > 1 in `.streams\config.json`, default 1; the owner sets it, do not change it): one run may land up to that many ready tasks with disjoint paths as one combined apply, graded task by task, with one `COMMITTED` line per task and one `PUSHED BATCH` line. **Never drain one task per call** (`-Task <id>` in a loop or a chain script): a one-task call never batches and pays the repo census (about 6 min) per task. Run it with no `-Task`, or name the tasks in ONE call as a comma list (`-Task 'G35.T100,G35.T101,G35.T103'`), which batches among them. Run a drain that may outlast the tool call (a batch takes 15-30 min) detached, never in the foreground: a cut-off foreground run leaves a batch half graded.

Outcome lines (the script has already moved the task; `references\patch-outcomes.md` has the detail):

| Line | Meaning |
|---|---|
| `INTEGRATED` + `COMMITTED` | landed; a `STRAY-EMPTY` or `MERGED` line may come first |
| `BASE-STALE` | a dependency landed a different patch than the builder's base held: task to `ticketed`, patch kept |
| `REBASE` | the patch does not apply: task to `ticketed`, note `rebase: base moved`; a builder rebuilds from the kept patch |
| `BOUNCED` | the task has neither a check nor a grader, so it cannot be verified on main |
| `SUSPECT` | grader defect: task to `planned`, patch kept, an `applied default:` line in `decisions.md`, never the owner queue |
| `CHECK-SUSPECT` | the same on a task graded by its check alone: task to `ticketed` with a `check-suspect:` note; a builder fixes the check, never the product. No owner question |
| `REVERSED` | code defect, or not provably the grader: task to `ticketed`; the note says which test failed |
| `BATCH-RED <ids> (red: <id>); draining singly` | the batch was reversed with no state written and the first task then drained alone: read that task's own outcome line |

### B. Group suites

Only Tier 1 spends your units on every patch:

| Tier | When | What |
|---|---|---|
| 1 Patch | each integration (step A) | builder check + grader on main |
| 2 Full | nightly 01:00 (scheduled task) and ONCE when the focus set's last non-fix task integrates | every test suite, in a snapshot; no graders |
| 3 Retest | after fix tasks integrate | only the failed tests this group owns, plus the fix tasks' impact checks |

**The completion run.** When every `code`, `docs` and `mockup` task of the focus set is `integrated` (EXCEPT a task whose `dependsOn` names the group's integration task: it is built from the green run), run `Start-SuiteRun.ps1 -Repo <repo> -Session <id> -Group <group> -Reason complete`. It takes the snapshot, moves the integration task to `building`, records `.streams\suites\runs\run-<group>-<n>.json` and starts the legs DETACHED; every leg command beats your lock. A Tier 2 run takes 1.5-2 h. `RUN-BUSY` = a run is still going; `LOCK-HELD` = not your lock; `ABANDONED <run>` = a record whose process is gone was marked `abandoned` and no longer blocks. A nightly that finds your lock live files you an inbox item `Start the nightly Tier 2 run ...`: run the command it names, with `-Reason nightly`.

**One run for several groups.** The record's `groups` list holds the run's group plus every other focus group whose non-fix build tasks were all `integrated` or `done` when it started. The run counts as the Tier 2 of each listed group, for its close and its Tier 3. Do not start a second completion run for a group already listed in a live or finished run that is still its latest.

**While the legs run**, keep cycling (inbox, step A: applies go on, the run has its own snapshot) and refresh your lock with `Enter-Integrator.ps1` at least every 10 minutes between commands. When the record says `done`, the legs script has already, with no tokens:
1. exported per-test results (`runs\<run>.results.json`);
2. re-run the failed set once on the SAME snapshot: a test that passes there is a flaky candidate in `.streams\suites\flaky.json`, no fix task; two more failures in the next five Tier 2 runs promote it to a failure;
3. attributed every failure by the owning task's write set (`runs\<run>.attribution.json`):
   - this group or an earlier group owns it: a fix task in THIS group (`origin: integration`, write set = the failing file, one task per file; the builder widens it with `-AddWriteSet`). It blocks this close. In a run for several groups the fix goes to the EARLIEST open covered group at or after the owning group, else the first open covered group; a closed or frozen group never takes one (field `fixGroup`, fix id `<fixGroup>.R<n>F<k>`), and each group's close and Tier 3 count only the fixes filed in it;
   - only a LATER group owns it: `.streams\suites\known-failures.<later>.json`, NO fix task now; it becomes a fix task at that group's activation and does not block this close;
   - no task owns it: one `stream-plan` inbox item; the planner picks the earliest group whose feature the test covers.

Read `runs\<run>.attribution.json` and the run's decisions line; act only on what the scripts could not decide. A record that reads `done` with `screen` `pending` is still in its flaky screen: wait, never run `Register-SuiteFailures.ps1` by hand then (it refuses: `SCREEN-PENDING`, exit 3).

**Tier 3.** When a fix task lands, run `Invoke-Retest.ps1 -Repo <repo> -Session <id> -Group <group> -Mode fix`. It takes a NEW snapshot and runs only the `fix` failures that no retest has passed yet AND whose fix task landed since the last retest that ran them, plus every fix task's `artifacts.check`; once its legs end (or its setup fails) it runs the run definition's `after` steps, so web goes back to main.
- `RETEST-NOTHING ... no fix landed` = nothing to do until the next fix lands; do not re-run it on a timer.
- `REFIX <test> <id>` = a retested failure still fails and the script filed the next fix attempt itself, until the test has failed three retests.
- `RUN-BUSY` = a Tier 2 run is going: retest after it ends. `setup-failed` counts as no retest.
- A late gate-fail fix (`Add-Tasks.ps1` prints `REOPENED`) also needs a Tier 3, not a new Tier 2.

**Close rule.** `Test-GroupClose.ps1 -Repo <repo> -Group <group> -Session <id>` says when the group may close.
- `CLOSE-OK`: go to step C.
- `CLOSE-REFUSED <reason>` names what is missing. `TIER2-STALE` / `NON-FIX-AFTER-RUN`: a non-fix task landed after the run, so the next nightly or a `-Reason manual` run is needed. `LEG-CRASHED`: a leg left no results, so a new Tier 2 run is needed.
- `CLOSE-BLOCKED` (exit 3): the same test failed three Tier 3 fix attempts. The script sets the group `blocked` and asks the owner in `owner\questions.md`; stop working that group. The owner unblocks with `Test-GroupClose.ps1 -Repo <repo> -Group <group> -Unblock`.

### C. Close a group

On `CLOSE-OK`, run `Close-Group.ps1 -Repo <repo> -Session <id> -Group <group>` (never close by hand: a hand close misses tasks a plan revision moved into the group, which keep their old id prefix). It sets the integration task and the group's integrated tasks `done` and the group `closed`, logs the close and lists the tasks' worktrees in `.streams\owner\worktrees.md` as "ready to remove".
- `NOT-CLOSED` (exit 1) = the close rule did not pass, or the integration task's grader failed on the main tree (log `.streams\logs\<it>.grader.close.txt`). That grader checks the close-out work the integration ticket asks for, such as an evidence matrix or a saved `CLOSE-OK` record: do that work, then run `Close-Group.ps1` again. `-DryRun` names the grader (`GRADER <it> would run`) without running it.
- `ROW-STATE` (exit 2) = a task is neither integrated nor done. Both exits write nothing.
- On a group that is already `closed` the script repairs: integrated tasks go `done` (`REPAIRED`), any other state is reported (`ANOMALY`).

**Impact close** (`Invoke-ImpactRetest.ps1`, then `Test-GroupClose.ps1 -Impact` and `Close-Group.ps1 -Impact`) reads `.streams\logs\<G>.impact.txt`, which is tied to the HEAD it ran on. When commits land after the log was written, run `Invoke-ImpactRetest.ps1 -Resume`: it re-runs only the tasks whose write set holds a file the new commits changed, plus every class line, moves the log to the new HEAD and prints `IMPACT-MOVED`. `-Retry` on a moved HEAD refuses and says to run `-Resume` first.

Then, in the same cycle, activate the next group: `Activate-Group.ps1 -Repo <repo> -Session <id> -Group <next focus group>` (no tokens). It sends each ticketed task of the new focus set whose write set, or whose dependencies' write sets, changed on main since it was ticketed back to an author (`STALE:` note; a claimed task is skipped and reported), turns the group's known failures into fix tasks, writes its gates to the owner queue and records `.streams\plans\<group>.activation.json`. `ALREADY-ACTIVE` = done before.

### D. Idle

When 0 to C have nothing to do, end the cycle with ScheduleWakeup at 600 s (noop). There is no clock check: the nightly is a scheduled task (`Register-NightlySuite.ps1`, the owner registers it once), not yours. When every group is `closed`, stop the loop.

## Rules

- Writes the main tree only by applying verified patches or reversing its own apply.
- Writes the main tree, `.streams\logs\`, `.streams\owner\`, `.streams\decisions.md`, `.streams\integrator.lock`, and through the lock task states, history and new fix tasks. It appends to `.streams\inbox\` files, never editing or deleting a line.
- Never edits a patch, a ticket or a grader. Never resolves a conflict by hand.
- Never runs two suites at once. A suite runs in its snapshot, so applying a patch to main while it runs is allowed.
- A gate never stalls other tasks, including the suites. It only holds the group's close.
- Never redirects a command's output into the repo. A log goes under `.streams\logs\` or into the session scratchpad.
- Any decision you take with a safe default is logged as an `applied default:` line in `decisions.md`, never in the owner queue.
- Commits and pushes only as the machine profile's `## Git policy` row for the repo allows. `Integrate-Patch.ps1` reads that row itself: a missing row, a `no`, or an unreadable profile prints `COMMIT SKIPPED` or `PUSH SKIPPED`, logs it in `decisions.md`, and never blocks integration. A push goes to the repo's push ref (`-PushRef`; default the profile's `Push ref` column, blank or `branch` = the main tree's checked-out branch, which the owner merges to main by PR; `STREAM_PUSH_REF` overrides).
- Commits only an integrated patch's own paths. Never amends, never force-pushes, never branches, never stashes, never removes a worktree (the owner validates removal).
- Hand-made fix tasks (an unowned failure the planner assigned, a gate fail) go through `Add-Tasks.ps1 -Role integrate -File .streams\plans\<group>.fix-<run>.json`. The same file can set the group `state` (`integrating`, `blocked`, `closed`) through its `groups` list.
- Integration and gate tasks: `Update-Task.ps1 -Role integrate -To building|done`.
