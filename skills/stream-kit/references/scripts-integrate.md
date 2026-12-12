# Scripts: integration, ad-hoc commits and group activation

Contents: `Integrate-Patch.ps1`; `Enter-Integrator.ps1`; `Invoke-IntegratorRun.ps1`; `Commit-AdhocChange.ps1`; `Activate-Group.ps1`.

## `Integrate-Patch.ps1`

`Integrate-Patch.ps1 -Repo -Session [-Task] [-NoCommit]`

Used by: integrate.

- Before an apply that touches a census path it refreshes `.streams\suites\census-baseline.json` (`{ head, dirtyHash, fails, at }`) by running the census on main when HEAD or the dirty tree changed, passes the patch paths to `Invoke-Grader.ps1 -CensusPaths`, and a census id red after the apply is a code defect (`census <ids> red only with this patch`), never `SUSPECT`.
- With `census.baselineOnRed` true in `.streams\config.json` a stale baseline is not refreshed before the apply: it is emptied, and only a census red in the grade reverses the patch, re-runs the census on main, rewrites the baseline and re-applies, so a red that main already has does not fail the patch (TIMING `baseline-census deferred`, `ran-on-red`).
- Applies the next patch in dependency order, then outputs `INTEGRATED` + `COMMITTED`, `BASE-STALE` (before any apply: a dependency patch the builder's base stacked, `base.deps`, changed before it landed, so the verdict was graded against code not on main; task to `ticketed`, patch kept, `lib\Streams.ps1 Get-DependencyBaseDrift`), `REBASE`, `STRAY-EMPTY <id> <files>` (before the apply: 0-byte untracked files at paths the patch creates are moved to `.streams\stray\<id>-<stamp>\` and the check re-run, put back when it still fails), `ALREADY-APPLIED` (the patch does not apply because main already holds it uncommitted, `git apply --reverse --check` clean: it is graded in place and then committed as an apply), `INTEGRATED <id> (already in HEAD)` (HEAD already holds it: the task is integrated with nothing applied or committed), `CHECK-SUSPECT` (the same evidence on a task graded by its builder check alone: task to `ticketed` with a `check-suspect:` note, patch kept, because an author may not edit a check), `SUSPECT` (grader defect: task to `planned`, patch kept; only when the patch matches the worktree AND every exact write-set file outside the patch matches between main and the worktree, else the main-tree drift is reported), `RETRY` (build/IO environment failure on main: task stays `built`, `ticketed` after 3; or any throw after the apply, such as a state write that timed out on the tasks.json lock: the patch is reversed and the task stays `built`), `REVERSED` or `NONE`.
- A commit never names a patch path under `.streams/` (the kit's excluded state, such as a task check a patch edits): the apply keeps it on main, and a task whose every path is there prints `COMMIT-NOTHING <id>`, integrated with no commit or push; a commit retry whose every path is there reads `UNCOMMITTED-CLEARED`, because an empty pathspec would take the whole dirty tree.
- Its tasks.json writes wait 90 s for the lock (`STREAM_TASKS_LOCK_WAIT_SECONDS`, 15 s elsewhere).
- One run per repo: a second concurrent run (even under the same session) prints `DRAIN-BUSY`, exit 4, and does nothing.
- `NOT-FOCUS <id>` for a built task outside the focus set: it stays built until its group is focus.
- A patch that fails `--check` only on composition files whose hunks only add lines is merged by those added lines (lib `New-CompositionMergedPatch`, ORDERED-BY-MERGE): `MERGED <id> <files>`, then `<id>.merged.patch` is applied, graded and committed; anything else is still `REBASE`.
- BATCH DRAIN: with `drain.batchMax` N > 1 in `.streams\config.json` (default 1: no batch) up to N ready tasks with disjoint patch paths, each applying alone on main and touching no id register (a composition file may be shared with the batch so far when the combined patch still applies: `git apply --check`), are applied as one combined patch and graded task by task on it (census once, on the last grade); all green prints `COMMITTED <id> <sha>` per task and pushes once (`PUSHED BATCH <ids> <sha> -> <ref>`); any red reverses the whole batch, writes no task state, prints `BATCH-RED <ids> (red: <id>); draining singly`, and the first task drains singly.
- BATCH LANES: with `drain.batchLanes` N > 1 (default 1: the serial grade) the batch tasks grade at once, lane 1 on main (the last task, which carries the census, and every task whose check or grader names docker, bash, Tests.Browser, Tests.E2E, playwright or Perf, since a lane tree lacks the ignored e2e stack env) and lanes 2..N each in a detached tree `<worktree root>-scratch\<batch>-lane<n>-<pid>` of main as graded (HEAD + the dirty diff + main's untracked files), one grader process per lane at a time; prints `BATCH-LANES <n> 1:<ids> 2:<ids> ...`, names the red task by the lowest batch index whatever lane finished first, and removes every lane tree after.
- CENSUS ONCE PER DRAIN: with `drain.deferCensus` true in `.streams\config.json` (default false: every grade runs the census) a task with a built focus successor that waits only on it (and on census-held tasks) grades without the census and is held in `uncommitted.json` with `holdFor` census (`CENSUS-HELD <id>`, integrated, not committed); the census-bearing grade of the last task of the chain flushes the held tasks: one census against a baseline taken with them reversed out, green commits each on its own paths and pushes HEAD once (`PUSHED CENSUS-FLUSH <ids> <sha> -> <ref>`, git policy rows as a task commit; a failed push is reported only), red re-applies them oldest first with a census after each and sends the first task that brings a new census id, and every held task after it, back to `ticketed`; a drain that finds nothing to take flushes held tasks left by a successor that bounced.
- `ID-CLASH <id> <ids>` (before the apply): the patch allocates in an id register (`ids.yaml`, lib `$script:AllocatorFileRx`, `Get-AllocatorDuplicates`) an id main already allocates, or allocates one twice; two tasks numbering the same next id in parallel both append cleanly, so the task goes back to `ticketed` to re-number (patch kept), never applied.
- COMMIT FAILED after a green grade (the task stays integrated) writes `.streams\uncommitted.json` (`{ id, patch, at, why }` per task; single and batch drains); every drain start retries each entry first by committing that patch's paths: `COMMIT-RETRIED <id> <sha>` (entry removed; the retry does not push, the next normal commit pushes HEAD), `UNCOMMITTED-CLEARED <id>` (its paths hold no change, entry removed, no commit), or `UNCOMMITTED <id> (...)` (kept for the next drain).
- CO-LAND: a task whose `artifacts.coLandWith` names another task is applied and graded, then prints `HELD-COMMIT <id> (co-lands with <other>...)` and waits in `uncommitted.json` with `holdFor` (never retried alone, never batched) until that task integrates; that task's commit takes both patches' paths in ONE commit, subject `<other> + <id>: <title>`, and prints `CO-LANDED <id> <sha>`.
- Red zone: a built task whose write set meets a red-zone glob (live list or its stored `redZone`) is not drained, named by `-Task` or not, until an owner release for its current patch: `RED-ZONE-HELD <id> (...)`; `Get-Claimable integrate` skips it too. A release counts only while the task's patch hashes to the released one, so a rebuild waits again.

## `Enter-Integrator.ps1`

`Enter-Integrator.ps1 -Repo -Session`

Used by: integrate.

- Takes or refreshes the single-integrator lock.
- Exit 5 = held by another session.

## `Invoke-IntegratorRun.ps1`

`Invoke-IntegratorRun.ps1 -Repo -Session -Log -Command [-WorkDir]`

Used by: integrate.

- Runs one long step-B command (build, suite) in a child process (in `-WorkDir`, the suite snapshot, when given) with its output in `-Log`, beating `integrator.lock` every 30 s so the watchdog never breaks a live run; exits with the command's code, `LOCK-LOST` (5) when another session holds the lock.
- The watchdog also skips the orphan reset for an integration task the live lock holder set building.

## `Commit-AdhocChange.ps1`

`Commit-AdhocChange.ps1 -Repo -Session -Id ADHOC-<yyyyMMdd>-<n> -Worktree -Title -TestProject -TestFilter [-Solution] [-WaitSeconds 1800] [-NoCommit]`

Used by: adhoc.

- Lands one ad-hoc change: exports the worktree's change to `.streams\adhoc\<Id>.patch`, waits for `integrate-patch.lock` then `main-grader.lock`, applies it to main, builds the solution and runs `dotnet test <TestProject> --no-build --filter <TestFilter>`.
- PASS commits exactly the patch's paths as `<Id>: <Title>` and pushes like Integrate-Patch (git policy rows, fail closed); a red build or test, or a filter that matches no test, reverses it.
- Outputs `COMMITTED`, `REVERSED` (exit 1), `NOTHING` (2), `REBASE` / `DIRTY` (3), `ADHOC-BUSY` (4).
- `STREAM_ADHOC_DOTNET` replaces dotnet (self-test).

## `Activate-Group.ps1`

`Activate-Group.ps1 -Repo -Session -Group [-DryRun] [-Force] [-FreshnessOnly]`

Used by: integrate (after a close), coordinator (record missing), status tick (`-FreshnessOnly` every tick for an ACTIVE focus group).

- `-FreshnessOnly` runs the freshness step alone, on the task's OWN write set only (a dependency landing its own files is the expected order of work and rides into the builder's base; another task's commit into MY files is staleness), prints `FRESHNESS <G> stale <n> skipped <n>`, writes no activation record, one decision line when a task moved.
- Full activation activates the new focus group: every ticketed task of its set whose write set, or a dependency's, changed on main since it was ticketed (`git rev-list -1 --before=<ticketedAt>`, `git diff`) goes back to planned with a `STALE: <files> since <sha> by <rows>` note (author refresh mode); a claimed one is `SKIP-CLAIMED`.
- In both modes a change to an append-only allocator file (lib `$script:AppendOnlyFileRx`, default `(^|/)ids\.yaml$`, `STREAM_APPEND_ONLY_FILES` overrides it) that only appends lines is not staleness; an edit or removal of an existing line still is.
- Turns `.streams\suites\known-failures.<G>.json` into fix tasks `<G>.KF<n>`, writes each gate once to `owner\questions.md` (`ACTIVATION-GATE`), records `.streams\plans\<G>.activation.json` with milestones M1-M3.
- `ALREADY-ACTIVE` when the record exists.
