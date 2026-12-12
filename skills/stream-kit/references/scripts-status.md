# Scripts: watchdog, status, cost and housekeeping

Contents: `Invoke-Watchdog.ps1`; `Get-StreamStatus.ps1`; `Build-StatusPage.ps1`; `Set-OwnerSeen.ps1`; `Get-StreamCost.ps1`; `Build-CostPage.ps1`; `cost-prices.json`; `Build-PriorityPage.ps1`; `Archive-TaskHistory.ps1`; `Compress-StreamInboxes.ps1`; `Prune-SuiteRuns.ps1`.

## `Invoke-Watchdog.ps1`

`Invoke-Watchdog.ps1 -Repo -Session`

Used by: status.

- Breaks stale claims, the integrator lock and dead inbox holds; reaps worktrees, exporting and attaching a patch first for any task that has not landed and KEEPING a tree whose work cannot become a patch; sweeps stale `tmp*.tmp` and `speedy-*` entries out of the host temp folder (`STREAM_TEMP_ROOT` overrides it, and a self-test must set it to its own scratch), and day-old tool/test leftovers (.NET random-name folders, `Microsoft.NET.Workload_*.log`, `MSBuildTemp*`, `speedy-*`, CrewChief test folders) from the top level of that folder and of `{ScratchRoot}` (`STREAM_SCRATCH_TOP_ROOT` overrides it for self-tests), at most `STREAM_TEMP_SWEEP_MAX` (2000) per pass with a `NOTE LEFT <n>` for the rest.
- The shapes live in one list, `lib\MachineConfig.psm1` `Clear-AIScratchLeftovers`, which the hourly scheduled task "AI scratch cleanup" (`bin\Clear-AIScratch.ps1`, registered by `install.ps1`, no Claude session) also runs over `{ScratchRoot}` together with its own week-unused-file rule, so an idle machine stays clean too.
- It also sweeps every path `git worktree list` REGISTERS, not just the directories under the roots tasks recorded, so a tree an author or verifier made by hand elsewhere is seen; it sweeps that path itself and never its parent as a root, because a sibling folder there belongs to nobody on this board.
- Build output (`bin` and `obj` only) is pruned ONLY while the drive is at `warn` or `low` against `Get-DiskNeedMB`, never on every sweep: a `built` tree is waiting for an integrator, and a rebuild costs the next session minutes it pays for nothing while C: has room.
- A prune keeps the tree and its source, and its `owner\worktrees.md` line names the band and the free space that caused it.
- Prints one line per action or `QUIET`, then any `JUNK` / `WARN` note.

## `Get-StreamStatus.ps1`

`Get-StreamStatus.ps1 -Repo [-Json]`

Used by: status.

- Read-only 6-line summary (with open inbox counts), or the page model.
- Dependency flags: `FOCUS-PULL` (tasks of unlisted groups in the focus set because focus work depends on them), `DEP-REVIEW: <n> root(s) ...` (model field `depReview`: each unmet dependsOn ROOT that holds 2+ ticketed tasks ticketed 2+ days ago behind edges with no reason - no planner text in `dependsWhy`, not a gate / integration / mockup / shared-file edge, and the waiting task's title does not name the dependency; roots are listed by waiter count with their edges, for plan review; `STREAM_DEP_REVIEW_MIN_WAITERS` / `_MIN_DAYS` override the thresholds), `DEP-MOVED` (a building task whose stacked dependency left built).
- Each group's `phases.tier2` (the page line under its date) reads `pending`, `running`, `ended`, `abandoned`, `closed`, or `held` while `.streams\suites\tier2-hold.json` (`{ since, by, reason, item, groups }`, empty `groups` = every group) records the owner's Tier 2 hold: the planner writes it when it relays such an order and deletes it at the go.
- Each role's live sessions split into working (holding a claim) and idle: a claim that comes back `NONE` writes an idle beat to `.streams\idle\<session>.json` and a claim clears it, so an idle poller counts as live inside its role's limit.
- A live session with no claim that wrote nothing for over 20 minutes counts as `quiet`, not idle: it has stopped claiming.
- Quiet builders beside claimable tasks raise a flag that names them.
- Beside the build sessions it counts the CLAIMABLE ticketed tasks, using `Claim-Task.ps1`'s own gates (released group, no live claim, no live inbox hold, `Test-BuildReady`).
- The model's `authorRank` lists each planned task that inherits an earlier group, with the task it comes through (`via`).
- Below the claimable buffer (2 claimable tasks per live builder) it raises `PIPELINE DRY: claimable N of target M` with the dominant reason (no author live, RED queue, waiting on unticketed dependency, authors behind, nothing ready), and the page marks the tile.
- It flags `main tree held <n> min by '<holder>'` when one holder keeps `main-grader.lock` past 20 minutes, and the model's `releases` (shown beside the claimable tile) counts author releases (planned to ticketed) per hour for the last 6 h.
- When tasks are ticketed but none is claimable, a flag names the root tasks the waiting chains bottom out on, and what each root needs (`needs author`, `owner gate`, ...).
- The claimable tile names the focus group; `PIPELINE DRY` gains the reason `focus group <G> exhausted`.
- The tasks line ends `left to plan N of M clauses (K in no group)`, the model's `leftToPlan`: acceptance clauses (`- id: AC-...` under `acceptance:`) of READY requirement files under `<repo>\docs\requirements` (found from the repo root first) that no task names in its why, title, tests or ticket and no COMMITTED stream-adhoc request names (`.streams\adhoc\<Id>.md` with a `<Id>:` commit on HEAD), per group by `scope.include` plus a no-group count.
- A retired task is its own bucket, `retired`, carved out of `done` like `ticketing` out of `planned`: never blocked, never landed (it feeds no delivery rate, no category total, no uncommitted list), and the clauses it names count as left to plan unless another task names them.
- It reads `unknown: <reason>` instead of a number when a closed group has a clause no task names (the match is then untrustworthy), the folder is missing, or a READY acceptance list cannot be parsed.
- `UNCOMMITTED <id>` flags each entry of `.streams\uncommitted.json`: a task integrated whose commit failed, retried by the next Integrate-Patch drain.
- The model's `owner.redZone` lists each held red-zone built task with its globs and the `Send-OwnerAnswer.ps1 -Target redzone:<id> -Answer yes` line; the page shows them in the owner queue.

## `Build-StatusPage.ps1`

`Build-StatusPage.ps1 -Repo -Session`

Used by: status.

- Renders `.streams\status.html` from that model (design in `status-page-head.html`).

## `Set-OwnerSeen.ps1`

`Set-OwnerSeen.ps1 -Repo [-At <time>] [-By]`

Used by: owner.

- Records when the owner last read the board in `.streams\owner\last-seen.json` (`{ at, by }`, UTC; `-At` sets a given time).
- `Build-StatusPage.ps1` then draws a "Since you last looked" panel: each task whose history moved after the marker, grouped by the state its newest such entry moved it to, and the inbox items filed after it, per inbox; with no marker it says how to set one.
- Prints `SEEN <local time>`; a bad `-At` is `REFUSED`, exit 2, nothing written.

## `Get-StreamCost.ps1`

`Get-StreamCost.ps1 -Repo [-ProjectsRoot] [-Json]`

Used by: status.

- Incremental transcript cost ledger (`.streams\cost\ledger.jsonl`, `cursor.json`, `summary.json`); dedupes repeated `message.id` lines, walks each session's `subagents\`, attributes by runner result or `.streams\sessions\<uuid>.json` (written by the owner's tab launcher, or once from a long session's own transcript: its `/stream-<role>` command and the `-Session <id>` it passed most), then task history; rows already written unattributed are re-attributed in place when their session resolves (`REATTRIBUTED <n>`); unattributed spend is kept.
- Prints `COST +<n> rows +$<usd> total $<usd> unattributed <pct>%`.

## `Build-CostPage.ps1`

`Build-CostPage.ps1 -Repo -Session [-Out]`

Used by: status.

- Renders `.streams\cost.html` from the summary (and `{StatusPageDir}\cost.html` when that row is set): by role, day, group, model, top 10 tasks, unit outcomes, rule flags.
- No model tokens.
- `NO-SUMMARY` (exit 2) before the first ledger run.

## `cost-prices.json`

Used by: -.

- Shipped list prices per model and token class (notional: the stream account is a subscription); copied to `.streams\cost\prices.json` on first run and edited there.

## `Build-PriorityPage.ps1`

`Build-PriorityPage.ps1 -Repo -Session [-Out]`

Used by: status.

- Renders `.streams\priority.html` (and `{StatusPageDir}\priority.html`; `.streams\priority-url.txt` from `status-url.txt`): the focus group's milestones M1-M3 with first-reached times (recorded on the activation record), ETA from the status forecast, focus spend, its owner queue and gates, and a matrix of the focus set in claim order then landed tasks (Author / Build / Integrate / Test cells with session and stage spend, est and actual minutes, stale / blocked-with-cause / gated highlights, `blocked: write set` counts per group), footer with the next group's counts.
- No model tokens.

## `Archive-TaskHistory.ps1`

`Archive-TaskHistory.ps1 -Repo -Session [-Days 7] [-DecisionDays 14] [-DryRun]`

Used by: status (daily).

- Moves the history of `done` tasks older than `-Days` to `.streams\archive\<group>.history.json`, leaving a stub (last `integrated` entry + last entry, note naming the archive); tasks never leave the board.
- Moves dated `decisions.md` lines older than `-DecisionDays` into `.streams\archive\decisions-<yyyy-MM>.md` (the month of each line), keeping headings, newer lines and one `Older decisions:` pointer line at the top.
- Prints `ARCHIVED rows <n> entries <n> decisions <n> lines`.

## `Compress-StreamInboxes.ps1`

`Compress-StreamInboxes.ps1 -Repo [-KeepDays 14] [-Session] [-DryRun]`

Used by: status (daily, same tick as `Archive-TaskHistory`), owner.

- Moves every inbox item whose latest status is `done` or `declined` and older than `-KeepDays`, all its lines together and in order, out of the live role inbox into `.streams\inbox\archive\<skill>-<yyyy-MM>.md` (month of the closing line); open, taken and forwarded items stay with their whole history.
- Each inbox is rewritten under its own per-file lock, so a racing send or status line is kept; the archive is appended first, so a crash leaves an item in both files, never in neither.
- The status tick marks its day done only when this and `Archive-TaskHistory` both succeed.
- A late `Set-InboxItem.ps1` on an archived id reads `NO-ITEM` (exit 2) and writes nothing.
- `Get-InboxItems.ps1 -IncludeArchive` finds archived items.
- Prints `COMPRESSED <skill> items <n> lines <n> bytes <before> -> <after>` per inbox (`WOULD-COMPRESS` with `-DryRun`), then `COMPRESS-DONE items <n> lines <n>`.

## `Prune-SuiteRuns.ps1`

`Prune-SuiteRuns.ps1 -Repo [-KeepDays 7] [-Session] [-DryRun]`

Used by: status (daily, same tick as `Archive-TaskHistory`), owner.

- Deletes the output folder `.streams\suites\runs\<run>\` (leg logs, trx, Playwright output, proofs, coverage) of a run whose record is not `running`, ended (else started, for an abandoned run) over `-KeepDays` ago, has its `<run>.results.json` (or is `abandoned`), and names only closed groups (`group` plus `groups`); the record, results, attribution, fixes and every other file beside the folders stay.
- A folder with no record is left and printed `ORPHAN`.
- Prints `PRUNED <run> <MB> MB` per folder (`WOULD-PRUNE` with `-DryRun`), `PRUNE-PARTIAL <run> <reason>` for one it could not delete whole, then `PRUNE-DONE runs <n> MB <n> kept <n>`; logs a deletion to `decisions.md`.
- Exit 0.
