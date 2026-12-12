# Scripts: the board and its tasks

Contents: `Init-Streams.ps1`; `Add-Tasks.ps1`; `Claim-Task.ps1`; `Update-Task.ps1`; `Revise-Task.ps1`; `Test-BoardOrder.ps1`; `Find-ArtificialBlockers.ps1`; `Find-TestBlockers.ps1`; `Find-UnnamedClauses.ps1`.

## `Init-Streams.ps1`

`Init-Streams.ps1 -Repo`

Used by: plan.

- Creates `.streams\` (with the role inboxes and the owner-answers inbox) and adds it to `.git\info\exclude`.
- Idempotent.

## `Add-Tasks.ps1`

`Add-Tasks.ps1 -Repo -Role plan|integrate -Session -File`

Used by: plan, integrate.

- Adds groups and tasks from JSON.
- Keeps the planner's `dependsWhy` (id -> reason) text, planner text ONLY: the mechanical classes (`shared file`, `group order`, `mockup first`) and `unstated` are derived by lib `Get-DependsWhy`, never stored, so an entry in the map always means the planner stated it.
- Refuses an empty or malformed id (`BAD-ID`: an id is letters, digits, `.`, `_` or `-`; a task with an empty id cannot be addressed by any script afterwards), a missing why, a missing write set, a kind no role takes (`BAD-KIND`: code, docs, mockup, gate or integration), overlapping write sets, a plan task in a closed group (`GROUP-CLOSED`: never claimed and cannot be moved out; a batch that reopens the group may add it), or an integration task that dependsOn a LATER group's task (`LATER-GROUP-DEP`: groups close in board order).
- An integration fix on a not-yet-landed task's file joins that task; on an integrated task's file it is chained after it (`CHAINED`); a fix to a group whose integration task is `done` reopens it (`REOPENED`).
- An integration fix never joins a task of a group no role works now (not released or integrating, frozen, or outside an owner-set `focus.groups`): it stays its own task and that task gains a dependsOn on it with a `dependsWhy` reason (`PARKED-AFTER`); a fix task (origin `integration`) is never parked, a fix on its file still joins it.
- Two tasks that share ONLY exact composition / registration files (lib `$script:CompositionFileRx`: `src/Composition/`, `Program.cs`, `*Module.cs`, `*ServiceCollectionExtensions.cs`, `Routes.razor`, the id register `ids.yaml`; no wildcard or directory entry) are not an overlap: ORDERED-BY-MERGE (lib `Test-MergeOrderedOverlap`), and `Get-BoardProblems` (so `Revise-Task.ps1` and `Test-BoardOrder.ps1`) skips those paths too.
- Red zones: a task whose write set meets a glob in `docs/streams/red-zones.yaml` (one `- <glob>` per line) is marked `redZone` with a history line, printed `RED-ZONE <id> <globs>`.

## `Claim-Task.ps1`

`Claim-Task.ps1 -Repo -Role author|build -Session [-Task <id>]`

Used by: author, build.

- Atomic claim: integration fix tasks first (they hold a group's close), then the group's order, then the critical path.
- For an AUTHOR claim the group is the task's EFFECTIVE group, the earliest group among the task and every task that depends on it (`Get-EffectiveGroupRank`), so a later-group root that holds earlier-group tickets is authored with that earlier group.
- Inside the effective group the author sort always puts a ready task first (every dependency built or later, so its ticket is claimable on release), then the chain; the build sort keeps each task's own group.
- Prints the task as JSON, or `NONE` (and then leaves the session's idle beat; a claim removes it).
- `-Task` claims exactly that task, skipping the sort but applying the same gates, and refuses with `REFUSED-TASK <id> : <gate>` and exit 2.
- The sort SKIPS a task named by a live `taken` inbox item (its task field, or an ask that LEADS with `<id>:`), because its artifacts are being rewritten; the skip is printed as a warning and `-Task` overrides it.
- Offers tasks from the focus set only (`Get-Claimable`); `-Task` on a task outside it refuses `not-focus`.
- A build claim does not offer, and `-Task` refuses, a task whose built dependency sits on a stacked patch that has changed (`Get-DependencyBaseDrift`, `lib\Streams.ps1 Test-DepsBaseReady`): the task waits until the integrator sends that dependency back (`BASE-STALE`) and it lands.
- A build claim also does not offer, and `-Task` refuses (`REFUSED-TASK <id> : write-set-clash, row(s) <ids> now building write a file of this row`), a task whose write set overlaps a task now `building`, a shared composition file excepted (ORDERED-BY-MERGE): a write set widened by `Revise-Task.ps1` after planning is never built on two trees at once.

## `Update-Task.ps1`

`Update-Task.ps1 -Repo -Task -Role -Session [-To] [-Note] [-Cause] [-Artifacts] [-Base] [-AddWriteSet] [-Beat] [-Release]`

Used by: all.

- The one way to change a task.
- A move to `ticketed` from any state but `planned` is a return and records a `cause` on its history entry: `-Cause` from the fixed list `verifier-fail`, `integrator-reject`, `prestage-failed`, `salvage`, `stale-claim`, `capacity-limit`, `plan-revise`, `base-moved`, `other` (the default); any other value is `REFUSED BAD-CAUSE`, exit 2, nothing written.
- QUALITY CAP: the third quality return (`verifier-fail`, `integrator-reject`) since the task's last cap park moves it on to `blocked` in the same locked write (role `quality-cap`, claim dropped, patch kept), files one `QUALITY-CAP <id>` line with every reject note in `owner\questions.md` and prints `QUALITY-CAP <id> blocked after 3 quality rejects`; harness returns and returns written before causes existed never count, and a release (`Revise-Task.ps1 -Release ticketed` or `planned`) gives three more tries.
- The status page shows quality rejects (`verifier-fail`, `integrator-reject`) and harness returns per built task over 7 and 30 days, and the median ticketed-to-integrated time (lib `Get-ReturnRates`, model key `returns`).
- Any call by the session holding the task's claim (a `-Note` too, not only `-Beat`) refreshes the claim's beat, so the watchdog never breaks the claim of a holder that is writing to its task.
- A `built` task moved anywhere but `integrated`/`done` writes a `DEP-MOVED <id> built -> <state>` history line on every `building` task whose base stacked it (`lib\Streams.ps1 Add-DependentBounceNotes`; the board flags it, and its hand-off meets `BASE-STALE` unless the dependency lands unchanged).
- A `-To built` by the build role appends the task's ledger line `- <task> | <base.worktree> | <utc> | built` to `owner\worktrees.md` (lib `Add-LineTo`, printed `LEDGER <task> built`), so no builder writes the ledger by hand.
- `-AddWriteSet` (author and build) is the auto-accepted widening of the unit's own claimed task's write set, logged to `decisions.md`.
- Exit 3 = `CLAIM-LOST`, exit 6 = `TRANSITION-REFUSED`, exit 7 = `WRITESET-OVERLAP`.
- `-To integrated` from `blocked` (integrate role) records a verified patch already on main, and is refused unless the kept patch reverse-applies clean on the main tree.
- An author holding a live taken `stream-author` item that names a `ticketed`, unclaimed task may set that task's `-Artifacts` (alone, no claim): stream-author step 0 rewrites such a task's grader; anything more is `REFUSED` (exit 2).

## `Revise-Task.ps1`

`Revise-Task.ps1 -Repo -Session (-File <batch.json> | -Task [-AddWriteSet] [-RemoveWriteSet] [-AddDependsOn] [-RemoveDependsOn] [-DependsWhy @{<dep>='<reason>'}] [-Title] [-Kind] [-ClearTests] [-Release auto|planned|ticketed|keep|block|retire] [-Note])`

Used by: plan, coordinator.

- Revises released tasks as one batch under the lock and releases blocked ones.
- `dependsWhy` (batch key, a map of dependency id to a one-line reason, or `-DependsWhy`) states why an edge exists: the key must be an edge the task holds after the edit (`DEPWHY-NO-EDGE`), one line of at most 200 characters (`DEPWHY-BAD`), an empty reason clears it, `removeDependsOn` keeps the stored reason (a dropped and re-added edge keeps its why), and a reason-only edit never releases a blocked task.
- `kind` (batch key, or `-Kind`) corrects the kind of a planned or blocked task no live session holds, to code, docs or mockup only (`BAD-KIND`, `KIND-STATE`, `KIND-CLAIMED`; a gate or integration kind is `KIND-FIXED`).
- An empty `tests` list means no change; `clearTests: true` (batch) or `-ClearTests` empties `tests.targeted` for a task with no test of its own, and naming both is refused (`TESTS-CONFLICT`).
- The stored map holds planner text only (lib `Set-DependsWhyDefaults` strips the derived classes `shared file` / `group order` / `mockup first` and `unstated`), so an entry always means the planner stated it.
- An edit that changes nothing but its note keeps the state: to release a blocked task, name `-Release auto`.
- `auto` releases a blocked task to ticketed only when the edit left its write set, tests and dependsOn alone; a scope edit sends it to planned for a re-author.
- `-Release planned` sends an unclaimed ticketed task back to an author (REAUTHOR-CLAIMED, REAUTHOR-STATE refusals).
- `-Release block -Note '<release condition>'` parks a planned or ticketed task that no live session holds, or withdraws an unclaimed `built` task whose patch has not landed (one locked write, role `plan-withdraw`, patch kept, `DEP-MOVED` notes on stacked building tasks; `BLOCK-DRAINING` while the integrator grades that patch on main), so a withdrawn built task can then be retired.
- `-Release retire -Note '<why>'` ends a BLOCKED task withdrawn as superseded: state `done` with a `retired` record (role `plan-retire`, so `Update-Task.ps1` cannot make the move), refused (`RETIRE-NO-NOTE`, `RETIRE-CLAIMED`, `RETIRE-STATE`, `RETIRE-WRITESET`, `RETIRE-DEPENDED`) unless it has a note, no live claim, an empty write set and no open task depending on it after the batch; prints `RETIRED`.
- A task already `done` as a withdrawal (never integrated, no patch, not a gate or integration task) is marked retired in place (`RETIRED <id> (backfill)`); `RETIRE-ALREADY`, `RETIRE-KIND` and `RETIRE-LANDED` refuse the rest.
- Refuses the whole batch (exit 2, nothing written) if the board would hold a cycle, an unknown dependsOn or an unordered shared file, or if an integration task would gain an edge onto a LATER group's task (`LATER-GROUP-DEP`).
- A write-set edit re-marks the task against `docs/streams/red-zones.yaml` (`redZone` set or cleared, `red zone <globs>` in the revise line).

## `Test-BoardOrder.ps1`

`Test-BoardOrder.ps1 -Repo`

Used by: plan, coordinator.

- Read-only order check: `CLEAN` (0), or `CYCLE` / `UNKNOWN-DEP` / `UNORDERED a / b : path` lines (2).
- An exact composition / registration path is never `UNORDERED` (ORDERED-BY-MERGE, see `Add-Tasks.ps1`).

## `Find-ArtificialBlockers.ps1`

`Find-ArtificialBlockers.ps1 -Repo [-Hubs <ids>] [-Session] [-Json] [-Apply]`

Used by: plan, coordinator.

- Read-only critical view of the dependsOn waits of every open focus-set task.
- Each unmet edge is `logical` (a `-Hubs` prerequisite, a task the waiting task's title names, an edge with a reason in the task's `dependsWhy` map (`stated`; a reason that only states the shared-file order, leading `file order`, `shared file`, `orders edits to` or `both write`, does not count and the edge is classed by its files), or no shared write-set file), `landing` (the dependency is building or claimed), `gate` (a gate or integration task) or `file-order` (a shared write-set file with a ticketed or planned, unclaimed dependency; `composition` when every shared file is a registration file, else `review`).
- A task whose every unmet ancestor is file-order prints as a `CANDIDATE` (flipping those edges makes it claimable), then one `SUMMARY` line; nothing is changed.
- `-Session` logs the summary to `decisions.md`.
- `-Apply` (needs `-Session`) flips the candidates through `Revise-Task.ps1`, one batch per candidate, re-scanning after each: the candidate drops its waits on the tasks it jumps, each jumped task it waited on directly gains it as a dependency, and every open task that waited on it gains its old waits, so each order through it stays explicit, and an added edge carries the moved edge's `dependsWhy` reason; a task moved earlier in the run is never jumped again, a refused batch prints `SKIPPED`; then `APPLY applied <n> skipped <n> claimable before <n> after <n>`, logged to `decisions.md`.

## `Find-TestBlockers.ps1`

`Find-TestBlockers.ps1 -Repo [-Session] [-Json]`

Used by: plan, coordinator.

- Read-only test-blocker review of the open, unclaimed focus-set tasks: a task whose grader or test clause cannot pass for a reason outside the task.
- `FLAG <signal>` lines: `main-red` (its notes say a test it needs is already red on main; route plan), `live-stack` (its ticket, grader or check needs docker, compose, a dev cert, Tests.E2E, Playwright or `*Live*`; route owner), `guard-test` (it cites a test file another open task's write set owns and no dependsOn path puts that owner first; the detail ends `; unordered` or `; owner after waiter`; route plan; an owner in a LATER group cannot be ordered first (`LATER-GROUP-DEP`: its failure is a fix task in that group), so that line reads `-> none` and `; later-group owner (<G>)`, is left out of the guard-test and flagged counts and is counted as `guard-later-group <n>` in the SUMMARY), `stale-pin` (an unresolved STALE marker: a note starting `STALE:` or `STALE-TICKET`, or a revise's `-- STALE:`, with no later re-ticket or `refresh` note, never the bare word; or a write-set file changed on main since its spill commit; route author).
- `EDGE no-shared-file` lines list each unmet dependsOn edge on a task it shares no write-set file with, for plan review; an edge with a `dependsWhy` reason is never listed.
- Then one `SUMMARY` line; nothing is changed.
- `-Session` logs the summary to `decisions.md`.

## `Find-UnnamedClauses.ps1`

`Find-UnnamedClauses.ps1 -Repo [-Session] [-Group] [-IncludeNoGroup] [-Apply]`

Used by: plan (every watch cycle).

- Keeps `left to plan` a number.
- Reads `leftToPlan.unnamedIds` from `Get-StreamStatus.ps1 -Json` for the CLOSED groups (plus the no-group ids with `-IncludeNoGroup`) and prints `UNNAMED <group> <n>: <ids>`, then `CLEAN`, or `DRY <n> clause(s)` without `-Apply`.
- `-Apply` (needs `-Session`) cuts ONE docs audit task `<group>.T<next>` in `-Group` (default the first focus group, else the first unclosed group) through `Add-Tasks.ps1 -Role plan`, naming every id in its why, write set `docs/audit/<id>-UNNAMED-CLAUSES.md`, and prints `CUT <id> <n> clause(s) in <group>`; a second run finds the ids named (idempotent).
- Exit 2 = `REFUSED` (no open group, or Add-Tasks refused).
