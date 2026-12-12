# Runners, `.streams\config.json` and mods

Contents: units and launch modes; pre-staged units; `.streams\config.json`; lessons; gates; the status tick; one planner; `Start-StreamRunner.ps1`; `Wake-StreamRunner.ps1`; `Add-Lesson.ps1`; `mods\stream-unit\`; `mods\stream-compact\`.

## Units and launch modes

- Each unit of work runs in a new Claude session: one ticket, one build, or one timed review.
- Three launch modes. Default: a headless `claude -p` session, its JSON result logged when it ends; its last line `UNIT-OUTCOME: <outcome>` stands in for `unit_done` (lib `Get-UnitOutcome`), so an `idle` headless unit backs a timed runner off too.
- `-Stream`: the same `-p` session with a live text feed in the runner's tab (one line per message and tool call).
- `-Live` (recommended for watching): an interactive session in the runner's own tab, so the unit shows live in the terminal; add `-Remote` to also turn Remote Control on, so claude.ai/code and the Claude app list it under its session id. The `stream-unit` mod (`mods\stream-unit`, loaded with `--plugin-dir`) gives it the `unit_done` tool; the skill's last call writes the unit's result file and the session exits.
- A unit in any mode (`-Live`, headless `-p` and `-Stream`) past its wall-clock limit (`-UnitTimeoutSeconds`, default author 1800, build 5400, others 1200) is ended and logged `TIMEOUT`; it counts as a failed run only when it wrote no result. A unit still at the prompt 120 s (`-ResultGraceSeconds`) after it wrote its result is ended as an ok run (`RESULT-GRACE`).

## Pre-staged units

- An author or build runner does the unit's plumbing itself before Claude starts: it takes the oldest actionable inbox item in the unit's name or claims the next task (`Claim-Task.ps1`, the gate's own selector).
- For a build it lays the worktree, proves the author grader RED (a not-red task bounces to `planned` with no launch), restores a kept patch and grades it.
- Then it writes `.streams\units\<session>\{task.json,unit.md}` and launches with `packet: <unit.md>`.
- An idle gated runner watches `tasks.json` and its inbox file (a stat every 5 s) instead of sleeping.
- A build unit that dies holding its claim has its worktree exported to the task's patch before the claim is released.
- `-NoPreStage` turns pre-staging off (Claude does the plumbing), for a comparison run.

## `.streams\config.json`

- **The owner sets the focus and the models in `.streams\config.json`** (written with empty fields by the first runner that finds it missing).
- `focus.frozen` (e.g. `["G26"]`) is an owner hold: no role claims or lands a task of a listed group, author spill and `Claim-Task.ps1 -Task` included (`REFUSED-TASK <id> : frozen`).
- `focus.groups` names the group(s) every work role is offered tasks from, e.g. `["G4"]` or `["G4", "G6"]`, read in the order written: the written order is the priority order the claims, the integrator's applies and the status page follow. Empty = the first unclosed group.
- Authors have their own queue: with no planned focus task they SPILL into the other released groups' planned tasks (group order, then ready-first), stamping the main commit in the task's `spill` field.
- Builders and the integrator never spill, and a spill ticket whose write-set files moved by the time its group is focus reads `STALE-TICKET` on the board and at the build claim.
- `defaults` and `roles.<role>` set `model`, `subagentModel`, `effort` and `promptCacheTtl`; the runner reads the file before every unit (`-Model` on the runner line overrides the model).
- An edit takes effect at the next unit; `Start-StreamRunner.ps1 -DryRun` prints the `FOCUS` and `CONFIG` it would use.

## Lessons

- Each role keeps lessons for its next units in `.streams\lessons\<role>.md` (`Add-Lesson.ps1`); every runner session reads its role's file before it takes work, and the coordinator prunes it.

## Gates

- Author and build runners launch only when the gate finds something to take; otherwise they sleep at no token cost.
- **Every role is gated.**
- integrate launches a unit only for an actionable `stream-integrate` item, a built task in the focus set whose dependencies are all integrated or done (`Get-Claimable integrate`, the drain's own rule), a group `integrating`, or a run of its own in flight (a live suite run record of its session, or a lock beat written after its last unit ended: lib `Get-IntegratorLockRun`).
- A `stream-integrate` item the integrator held with an `until:` time holds back the built-task and integrating-group launches until that time (lib `Get-InboxBackoffHold`; an open item and a run in flight still launch).
- plan and kit launch only for an actionable item in their inbox (plan still waits out a live planner).
- The coordinator (no inbox of its own: it works the kit inbox) launches for open plan or kit items with no live session of that role (it stands in), a change in the status page's flags, free RAM under 6 GB, its first unit after the runner started, or `STREAM_COORDINATOR_REVIEW_SECONDS` (7200) since its last unit.
- With nothing to take a timed runner shows the same IDLE report as a work runner and watches its inbox (integrate also `tasks.json`); the fallback re-check is integrate 600 s, plan and kit 600 s, coordinator 1200 s.

## The status tick

- **status is a script tick, no model call.** Every 300 s the runner itself runs: `Invoke-Watchdog`; `Get-InboxItems -All -Wake` (a met held inbox item gets its `woken` line); `Get-StreamStatus` (the terminal lines); `Build-StatusPage`; `Get-StreamCost` + `Build-CostPage`; `Build-PriorityPage`; `Archive-TaskHistory`, `Compress-StreamInboxes` and `Prune-SuiteRuns` (first tick of each UTC day, marker `.streams\runners\status-archive.day`, set when the first two succeed); `Activate-Group` for a focus group without `plans\<G>.activation.json` and `Activate-Group -FreshnessOnly` for every focus group that has one (a ticketed task whose own files moved on main since it was ticketed goes back to an author now, not at the next activation).
- Then it prints ONE `STATUS-TICK` heartbeat line.
- A failed step is on that line and, once per script per runner, a `stream-kit` bug item.
- Each step waits `STREAM_TICK_LOCK_WAIT_SECONDS` (60) for tasks.json, not 15 s, unless `STREAM_TASKS_LOCK_WAIT_SECONDS` is set.
- A step that lost a lock race (`lock busy for <n>s`, `being used by another process`) reads `BUSY` and prints `TICK-BUSY`; it is filed only after `STREAM_TICK_BUSY_REPORT` (3) busy ticks in a row.
- A Claude unit (`/stream-status inbox`) is launched only when the `stream-status` inbox has an open item, or on a forced wake, which runs the tick first so the pages are rebuilt now.
- Every `STATUS-TICK`, `TICK-BUSY` and `TICK-FAILED` line is also appended to `.streams\logs\status-tick.log`, so a session outside the runner tab can read what the ticks did.

## One planner

- One planner at a time: a plan launch waits one interval (`LIVE-PLANNER <session>`) while another `plan*` session wrote task history, or took or closed a `stream-plan` item, inside 30 minutes (the coordinator's liveness rule).

## `Start-StreamRunner.ps1`

`Start-StreamRunner.ps1 -Repo -Role author|build|integrate|plan|status|kit|coordinator [-Live [-Remote] | -Stream] [-IntervalSeconds] [-UnitTimeoutSeconds] [-ResultGraceSeconds] [-LaunchCheckMinutes] [-NoPreStage] [-Model] [-MaxRuns] [-Tab <name>] [-DryRun]`

Used by: owner.

- Fresh-context runner.
- `-Tab` records the terminal tab it runs in (state file `tab`) and makes it also stop, alone, on `STOP-tab-<tab>` or `STOP-<runner id>` (non-alphanumeric runs become `_`), deleting that file as it exits.
- It runs a role as a series of new Claude sessions, one per unit of work, with bypassPermissions (and `--permission-prompts none` under `-p`).
- Default mode is headless `claude -p`; `-Stream` adds `--output-format stream-json --verbose` and prints one line per message and tool call (raw events kept in a `.jsonl`); `-Live` runs an interactive session in the runner's own console with `--plugin-dir mods\stream-unit` (and `--remote-control <session>` only with `-Remote`) and the command as its starting prompt, reads the mod's result file (`STREAM_UNIT_OUT`) as the unit result, logs `NO-RESULT` for a session that exited without `unit_done`, and ends a session past `-UnitTimeoutSeconds` with everything it started (`TIMEOUT`, in every mode: `Start-StreamRunner.ps1` ends a `-p` or `-Stream` unit the same way), or one still running `-ResultGraceSeconds` (120) after its result file landed (`RESULT-GRACE`, an ok run: its `/exit` can be swallowed by a later background-task notice).
- Each `-Live` unit gets its own transcript id (`--session-id <uuid>`), and the runner reads that transcript every `STREAM_RUNNER_QUOTA_CHECK_SECONDS` (10).
- When it sees the account's usage-limit rejection (`quotaLimits.status` `rejected`), it ends the unit at once (`USAGE-LIMIT`, never a failed run, so no backoff).
- It then writes `.streams\runners\quota-hold.json`, which holds the stated reset plus 30 to 150 s of jitter, at most `STREAM_RUNNER_QUOTA_MAX_WAIT_SECONDS` (21600).
- Every runner of the repo then waits on that hold (`QUOTA-HOLD until <t>`) and launches nothing (while it stands, one runner per repo makes a one-turn `claude -p` call on the units' model every `STREAM_RUNNER_QUOTA_PROBE_SECONDS` (1800, 0 = off; `STREAM_RUNNER_QUOTA_PROBE_CMD` replaces the call in self-tests): a success moves the hold aside to `quota-hold.lifted-<stamp>.json` and every runner resumes, printed `QUOTA-PROBE LIFTED`; a rejection keeps it, `HELD`).
- Time on an open permission prompt (the mod's `<result>.waiting.json` says waiting) does not count toward the limit: the runner retitles its block or tab `<tab> - NEEDS YOU` (Wave: `wsh setmeta frame:title` plus a bell badge; WezTerm: `set-tab-title`), sets its state to `waiting on owner`, files one `ESCALATE` line in `owner\permission-prompts.md` (never `owner\questions.md`: a prompt is not an owner question; the status page counts that file as `owner prompts`) and re-writes it `RESOLVED` once answered, and beats every claim the unit session holds (every `STREAM_BEAT_SECONDS`, 60) so the watchdog does not break it while the owner owes an answer.
- Outside a prompt it beats them too whenever the unit's transcript or a subagent transcript under `<session>\subagents` was written since the last check (every `STREAM_BEAT_SECONDS`, `Get-UnitActivityTime`), so a long blocking Agent call keeps the claim and a hung unit loses it at the claim limit.
- The unit sees `STREAM_UNIT_TAB`.
- When a WORK unit (author, build) ends while it still holds an inbox item, the runner re-opens the item at once (the by column reads `RUNNER RE-OPEN, unit <session> ended <code>`) and appends `inbox\evidence\<id>.progress.md`, naming the work files the unit changed under `.streams\` and its last beat note, so the next holder continues instead of restarting; a timed role keeps its session across units and keeps its items.
- The unit's rules give its wall-clock limit and tell it to split work that will not fit into continuation items and to say in every beat note what is DONE.
- After every `-Live` unit the runner restores the console's input/output modes and resets terminal modes (alternate screen, cursor, mouse, bracketed paste, keyboard protocols), so a killed session never leaves the tab dead.
- The machine config is checked through the `ai` launcher (`ai.ps1 --version`, which applies a changed install) at start and once `-LaunchCheckMinutes` (60) have passed, and each session starts directly with the environment `ai` sets (CLAUDE_CODE_TMPDIR, AI_LAUNCH_REVISION, the installed AI_* env); an invalid machine config (ai exit 2) is a failed launch (`LAUNCH-CHECK REFUSED`).
- The rules go in a file (`--append-system-prompt-file`) beside the unit's result.
- An appended system prompt names the session id (new per launch for author and build, fixed per runner for the timed roles, so the integrator lock carries over) and the headless rules: one cycle, no ScheduleWakeup, never end the turn with its own work running, start long runs detached with `Start-Process` (a detached child outlives its session).
- The author and build gate uses the claim's own rules (`Get-BuildClaimable`, planned tasks in released groups, actionable inbox items) and makes no model call.
- While a work runner has nothing to take it shows an **IDLE report** instead of one cryptic line: `priorities` (the focus groups in the owner's order and the released groups), `why idle` (from `Get-Claimable`: how many candidate tasks sit in the focus and how many are claimed by live sessions, held by an inbox item, waiting on which dependency and its state, in an unreleased group, or outside the focus; an author also says its spill found nothing free), `last unit` (session, outcome, task or item, minutes, cost, end time), `this runner` (units and cost since it started, by outcome) and `next look` (the board watch plus the fallback time).
- The block prints when the runner turns idle and whenever the reason changes, with one `still idle since <t> (<n> min): <reason>; next look by <t>` line per `-IntervalSeconds` between; the tab reads `<tab> - idle` until the next launch; the same report sits in the runner state file (`idle`, `lastUnit`, `tally`).
- `-DryRun` prints the block after `IDLE nothing to take for <role>`.
- A plan launch is skipped for one interval while another `plan*` session is live (`Get-LivePlanner`; `IDLE live planner <session>` under `-DryRun`).
- A failed launch backs off 900 to 3600 s.
- A pre-stage that loses a lock race (`lock busy for <n>s`, tasks.json or an inbox) or meets a file another process holds (`being used by another process`) is not a failed run: it logs `PRESTAGE-BUSY` and `BUSY-RETRY <n> s` and tries again after a random wait up to `STREAM_RUNNER_BUSY_RETRY_SECONDS` (30, at least a sixth of it), and the first unit waits a random 0 to `STREAM_RUNNER_START_JITTER_SECONDS` (30) after the launch check (`START-JITTER`), so runners started together do not stampede the lock.
- A pre-stage busy `STREAM_RUNNER_BUSY_MAX` (5, 0 = off) times in a task is no longer contention: it is a failed run (`PRESTAGE`, result file, `BACKOFF`), with a `BUSY-LIMIT <n>` line; every pre-stage line is also appended, with its UTC time and runner id, to `.streams\logs\runner\prestage.log`, so another session can read why a pre-stage failed.
- The runner stops on a STOP file, when every group is closed, or at `-MaxRuns`.
- `-DryRun` prints `GATE`/`IDLE`, `RUN`, `SESSION` and `RULES` and launches nothing.
- **Perf hold:** while `.streams\runners\perf-hold.json` stands (see `Invoke-SuiteLegs.ps1`), an author or build runner launches no unit and claims nothing, checked before the pre-stage claim: it prints `PERF-HOLD <leg> by <session>` and looks again in 30 s; `-DryRun` prints the same line and exits before `PRESTAGE`.
- A unit already running is not stopped.
- The author and build gate is `Get-Claimable`, the claim's own selector.
- Timed roles back off (`lib\Streams.ps1 Get-RunnerWait`): a plan, status, kit or coordinator unit that ended `idle` with an empty inbox doubles the next wait up to 1200 s (`BACKOFF-IDLE`), and an inbox write wakes the runner (`WAKE`); after any other unit a gated timed role is back at its gate within 30 s.
- **Timed gates and the status tick:** integrate, plan, kit and coordinator launch only when `Get-TimedGate` finds work (`GATE <reason>`; see Gates above) and otherwise show the IDLE report (`why idle` names the gate's reasons: `<skill> inbox: no open item`, `no built row in the focus set`, `no group integrating`, the coordinator's RAM, flag and next-review line); status runs `Invoke-StatusTick` every interval and launches `/stream-status inbox` only for an open item, `-MaxRuns` counting ticks for that role.
- `-DryRun` prints `TICK ...` for status, then `GATE`/`IDLE` for every role (an IDLE print adds `CONFIG`, `CHECK` and `SESSION` and no `RUN`).
- When the scoped-autoapprove hook (`{ClaudeHome}\scripts`, PermissionRequest) answers a unit's permission prompt about work inside the repo, scratch and profile-access roots itself, the runner prints `APPROVED <n> in-scope permission prompt(s)` after the unit's EXIT line; the lines are in `<result>.approvals.log`.
- **Wake on demand:** every wait (the idle board watch, a timed role's idle backoff, the failure backoff, checked in 15 s steps, and the status tick wait) also ends on a newer `.streams\runners\WAKE`, `WAKE-<role>` or `WAKE-<runner id>` file (lib `Get-WakeRequest`), written by `Wake-StreamRunner.ps1`; the runner prints `WAKE <file>`, resets its idle streak and backoff, and a `force` wake skips the gate once.
- **Stale code:** between units the runner re-hashes `Start-StreamRunner.ps1` and `lib\*.ps1` (lib `Get-RunnerCodeHash`); on a change it writes `staleCode` to its state file (the status page flags `STALE-CODE <runner>`) and starts itself again in the same console with the same arguments, runner id and session (`STREAM_RUNNER_REEXEC_IDS`, lib `Get-RunnerReexecArgs`), so the integrator lock carries over; the first process stays as the launcher (a child that finds stale code again exits 42 and is started anew), and `STREAM_RUNNER_REEXEC=0` only prints `STALE-CODE`.

## `Wake-StreamRunner.ps1`

`Wake-StreamRunner.ps1 -Repo [-Role all|author|build|integrate|plan|status|kit|coordinator] [-Runner <id>] [-Tab <names>] [-Force] [-Reason] [-Session]`

Used by: owner, plan (the owner's wake front end), any session.

- Wakes runners now instead of after their idle watch or backoff: writes `.streams\runners\WAKE` (`-Role all`, the default), `WAKE-<role>` or `WAKE-<runner id>`; the file is never deleted, each runner remembers the newest wake it acted on.
- `-Force` makes the woken runner skip its gate once and launch a unit.
- `-Tab 'Builder 1','Builder 2'` names runners by their terminal tab (the `tab` field of `runner-*.json`, case-insensitive, the live runner only, the newest when a tab was reused) and writes one `WAKE-<runner id>` each; an unknown tab prints `UNKNOWN-TAB` and the live tabs, writes nothing, exit 2.
- Prints `WAKE <file>` and the live runners it addresses; logs `decisions.md`.
- A runner started before this script was installed ignores the files until it is restarted.

## `Add-Lesson.ps1`

`Add-Lesson.ps1 -Repo -Role -Session (-Task -Text | -Remove -Reason)`

Used by: runner sessions, coordinator.

- Adds one lesson line (`<date> <task> <session> <lesson>`, 240 characters at most) to `.streams\lessons\<role>.md` under the tasks.json lock; refuses (exit 2) a multi-line, empty or secret-looking lesson.
- Keeps 40 lessons, dropping the oldest and logging each drop in `decisions.md`.
- `-Remove` prunes every lesson containing the text, logged with its `-Reason`; exit 3 = `NO-MATCH`.

## `mods\stream-unit\`

Used by: runner (`-Live`).

- The Claude Code mod a `-Live` session loads with `--plugin-dir`.
- It registers `unit_done({ outcome, note })` only when `STREAM_UNIT_OUT` is set; the call writes the unit's result file (`result`, `is_error`, `num_turns`, `total_cost_usd`, `outcome`, context fill) and the session runs `/exit` when that turn completes.
- A subagent's turn never ends the unit.
- While a tool call shows a permission prompt (`tool.check` verdict `ask`) it writes `<STREAM_UNIT_OUT>.waiting.json` `{ waiting: true, since, count, tool, reason }` and a notice under the dialog; when every prompted call resolves it writes `{ waiting: false }`.
- The dialog itself is the engine's; a mod cannot move it.
- Tests: `claude plugin test mods\stream-unit`; `claude plugin validate` must be clean.

## `mods\stream-compact\`

Used by: long sessions.

- The mod a long `/loop` session loads with `--plugin-dir`.
- When `STREAM_COMPACT_PCT` is set, after each main-session turn it compacts once context fill reaches that percent (`$.session.compact`, with instructions to keep the loop, repo, session id, work in hand and owner decisions); a refused compaction retries after the next turn.
- Interactive sessions only: headless `-p` refuses `$.session.compact`.
- Tests: `claude plugin test mods\stream-compact`.
