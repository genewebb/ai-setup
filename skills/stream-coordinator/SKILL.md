---
name: stream-coordinator
description: v0.10. Stream kit supervisor. It runs unattended and never prompts. Each cycle it reads the whole board and every inbox, then keeps work flowing. It works the kit inbox (fix, test, publish), stands in for stream-plan when no planner session is live (write-set and dependsOn revisions through Revise-Task.ps1, blocked-task release, follow-up tasks), and diagnoses stuck flow: dead or silent sessions, stale work to salvage, starved fix tasks, false flags, and memory pressure. It logs one line per cycle and notifies the owner only for a decision only the owner can make. Use for /stream-coordinator (run under /loop 20m; every cycle works the inboxes), /stream-coordinator once, and /stream-coordinator blockers.
---

# stream-coordinator

Supervise the stream kit: watch every role, fix the kit when the kit is the reason work has stopped, and do plan work
when no planner is running.

- `/stream-coordinator repo: {StreamRepo}`: run under `/loop 20m`. To start the role or change how it runs (`/loop`,
  the runner, its gate, a live view), read `references\start.md`.
- `/stream-coordinator once`: one cycle, no loop.
- `/stream-coordinator blockers`: a read-only answer to "what is blocking us". Read `references\blockers-report.md`.

Keep each cycle well under 20 minutes; a cycle that runs over is not repeated by the loop, it only delays the next one.

One coordinator per repo: at the start of a cycle, if `.streams\coordinator.log.md` shows another session's `tick` line
less than 25 minutes old, print that and end the cycle.

Session id: the `session: <id>` in your start prompt. Use it on every script call. Without one in the prompt, use
`coord-<yyyyMMddHHmm>`.

Lessons: a runner session reads `.streams\lessons\coordinator.md` before it claims or takes work. Add a lesson only for something a later unit needs and cannot read from `.streams\`:
`Add-Lesson.ps1 -Repo {StreamRepo} -Role coordinator -Session <id> -Task <id> -Text "<one line>"`. Never ticket detail, never a secret.

## Scripts

All live in `stream-kit\scripts` (see the stream-kit SKILL for the full table).

| Script | Use |
|---|---|
| `Get-StreamStatus.ps1 -Repo` | Board counts, inbox counts, flags. |
| `Get-InboxItems.ps1 -Repo -All -Open` | Every open or overdue inbox item. |
| `Set-InboxItem.ps1` / `Send-InboxItem.ps1` | Take (lock-checked, exit 8 = someone else has it) and close items, or file one to a role. |
| `Revise-Task.ps1 -Repo -Session (-File <batch.json> \| -Task ...)` | ALL plan edits to released tasks: write sets, dependsOn, title, tests, blocked release. Refuses the whole batch if the board would not stay ordered. |
| `Test-BoardOrder.ps1 -Repo` | Read-only order check: `CLEAN`, or `CYCLE` / `UNKNOWN-DEP` / `UNORDERED a / b : path`. |

## One cycle

FOCUS: you are offered tasks from the FOCUS SET only - the focus groups' tasks plus their unlanded dependencies
(`lib\Streams.ps1 Get-FocusSet`). A claim that reads NONE means the focus group has nothing for you now; never look
for work in a later group, and never file an author or build inbox item about a later-group task
(`Send-InboxItem.ps1` refuses it: NOT-FOCUS). `Integrate-Patch.ps1` prints NOT-FOCUS for a built later-group task and
leaves it built. Exception: authors SPILL into other released groups' planned tasks when the focus has none for them;
builders never do. A `STALE-TICKET <id>` flag names a spill ticket whose write-set files moved since it was written:
not a kit fault; the builder re-reads it (stream-build SPILL TICKET).

Do these in order. Keep each step short; the whole cycle should take minutes.

1. **Status.** Run `Get-StreamStatus.ps1` and `Get-InboxItems.ps1 -All -Open`. Also read:
   - the last entry in `.streams\coordinator.log.md`, to compare counts;
   - `.streams\integrator.lock` (beat);
   - claims and history in `tasks.json` for session liveness (see step 4).

   **Inbox report (required every cycle).** Open the cycle's report to the owner with one line that gives the count
   per inbox and says the coordinator is working, for example
   `Inbox: kit 0, plan 18, author 0, build 0, integrate 1, status 0. Coordinator working: taking 18 plan items.`
   Write the same counts in the step 6 log line. A cycle that finds 0 items still prints the line, so the owner can
   see the check ran.

   **Activation check.** For EACH focus group (`.streams\config.json` `focus.groups` may name more than one;
   `Get-FocusGroups` lists them), when `.streams\plans\<focus group>.activation.json` does not exist, run
   `Activate-Group.ps1 -Repo <repo> -Session <you> -Group <focus group>`. It prints `ALREADY-ACTIVE` when another
   session got there first. Log the `ACTIVATED` line in the step 6 log line.

   **Owner answers.** The owner files answers with
   `Send-OwnerAnswer.ps1 -Target <questions|gate|worktree|redzone>:<id> -Answer "<text>"`. When
   `.streams\inbox\owner-answers.md` has an open item, run `Apply-OwnerAnswer.ps1 -Repo <repo> -Session <you>` before
   step 2. It applies each item through the verb that owns it and closes it `done` or `declined`. Log the
   `APPLY-DONE <n>` line in the step 6 log line. The open count is in the inbox report line as `owner-answers <n>`.

2. **Kit inbox.** Work every open `stream-kit` item by `references\kit-inbox.md`. Read it only when an item is open or
   step 4 finds a kit-caused stall.

3. **Plan inbox and blocked tasks.** Only when no planner session is live. A planner is live when any `plan*` session
   wrote history in the last 30 minutes, or holds `taken` items younger than 30 minutes. If one is live, leave its
   items alone: two planners must not edit one task. When the coordinator does act as planner, follow
   `references\plan-stand-in.md`. Never plan outside released groups. Never retire a task. Never change a group's
   scope.

4. **Stuck flow.** Look for each of these, work out the cause from the role's latest history and logs, then act:
   - **A silent session.** No history and no claim beat for longer than its role's limit (author 30 minutes, build 45,
     integrator 20). Beats never write history, so check claims and `integrator.lock` too.
     - The most common cause is a session waiting on a tool-approval prompt. It is not dead.
     - Tell the owner which session is silent. Only the owner can see or restart a session.
   - **Stale work.** A broken claim or a dead builder can leave work in a worktree. Salvage it by
     `references\stuck-flow-actions.md`. Never salvage a task another live session holds.
   - **An inbox item past its limit.** Find out why its role has not taken it: no live session, the task it waits on is
     blocked, or the item is only a note ("when X is re-authored ..."). File or forward it only if that moves it.
   - **Build starvation.** Ticketed work is buildable, no builder is free, and a build item or a nearly-finished task is
     past its limit. Finish that one task by `references\stuck-flow-actions.md`. Do this at most once per cycle, and
     tell the owner.
   - **Kit-caused stalls.** A script refusing valid work, a flag that is wrong, or an ordering that starves a task.
     Fix it through step 2's procedure, even without an inbox item.
   - **Artificial blockers.** Run `Find-ArtificialBlockers.ps1 -Repo <repo> -Session <coord id>` (read-only). When no
     planner is live, apply the candidates with `Find-ArtificialBlockers.ps1 -Repo <repo> -Session <coord id> -Apply`
     (it prints `APPLY ... claimable before <n> after <n>`), then `Test-BoardOrder.ps1` must print `CLEAN`; with a live
     planner, file one `stream-plan` item naming the candidates.
   - **Test blockers.** Run `Find-TestBlockers.ps1 -Repo <repo> -Session <coord id>` (read-only). When no planner is
     live, act on the `plan`-routed flags as the `Find-TestBlockers.ps1` step of the stream-plan watch cycle says; with a live planner, file one
     `stream-plan` item naming them. `live-stack` flags go to the owner queue once per task.
   - **False flags.** Recognize these and do not act on them:
     - an integration task "building" for hours while its group's fix tasks run: the fix and retest loop;
     - a conditional inbox note whose condition does not hold yet;
     - a builder with a fresh beat but old history.
   - **Lessons.** Read every `.streams\lessons\<role>.md` the runner sessions add to. Prune a lesson that is wrong,
     stale, holds ticket detail or anything that looks like a secret:
     `Add-Lesson.ps1 -Repo -Role <role> -Session <coord id> -Remove "<text in the lesson>" -Reason "<why>"`
     (it keeps 40 at most per role, refuses a prune without `-Reason`, and logs each prune in `decisions.md`). Never add or reword another role's
     lesson.
   - **Runner units.** `.streams\runners\*.json` and `.streams\logs\runner\` hold each runner's state and one result per
     unit. A `TIMEOUT` or `NO-RESULT` unit (a `-Live` session that hung, or exited without `unit_done`) is a stuck
     session: read its result file and the task history, and treat it like a silent session.

5. **Memory.** When host free RAM is below 6 GB:
   - List the top consumers in the log.
   - Stop only containers the streams do not use.
   - Never stop the web or warehouse containers, and never stop Profisee (IIS pools, w3wp) unless the owner has allowed
     it for this run.

6. **Log.** Append one line to `.streams\coordinator.log.md`:
   `- <utc> tick (<session>): planned N / ticketed N / building N / built N / integrated N / done N / blocked N | inbox: kit N / plan N / author N / build N / integrate N / status N | actions: ... | risks: ...`

   Correct the line in place if a number turns out wrong. Notify the owner (PushNotification, one line, under 200
   characters) only for something only the owner can do or decide, such as:
   - restarting dead or silent sessions;
   - a gate;
   - a scope question with no recommended option.

## Rules

- **Writes only these:**
  - `tasks.json`, through the kit scripts;
  - inbox events;
  - `.streams\decisions.md`, `.streams\coordinator.log.md`, and `.streams\patches\` (salvage);
  - kit files, through `Publish-KitFile.ps1`, after both self-tests pass;
  - lesson prunes, through `Add-Lesson.ps1 -Remove`.
- **Never:**
  - remove worktrees or branches;
  - force-push or commit (the integrator commits);
  - run `git checkout`, `git reset` or `git clean` on any tree;
  - build or test in the main tree (use `Invoke-Grader.ps1`, which holds `main-grader.lock`);
  - edit application code.
- **Never acts for a live role.** It stands in for stream-plan only when no planner is live, and for one build only
  under starvation. It never authors tickets, and never integrates.
- **Every change it makes is logged:**
  - task history under its session id;
  - one decision line per batch;
  - one coordinator-log line per cycle.
- **Owner authority is standing but scoped:** it takes the recommended option, logs it, and lets the owner adjust at
  manual testing. With no recommendation, it takes the option that keeps the most work moving and says which one in
  the log.
- **Say so when something is unknown:**
  - why a cron job did not fire;
  - whether a silent session is dead or waiting on an approval;
  - whether a salvaged patch will apply.

  Write "unknown", never a guess.
