# Scripts: suite runs, retests and group close

Contents: `New-SuiteSnapshot.ps1`; `Start-SuiteRun.ps1`; `Add-SuiteRunGroup.ps1`; `Invoke-SuiteLegs.ps1`; `Export-SuiteResults.ps1`; `Invoke-Retest.ps1`; `Register-SuiteFailures.ps1`; `Test-GroupClose.ps1`; `Close-Group.ps1`; `Register-NightlySuite.ps1`; `Invoke-NightlySuite.ps1`.

## `New-SuiteSnapshot.ps1`

`New-SuiteSnapshot.ps1 -Repo -Session -Group -Run [-CopyIgnored <files>] [-Log]`

Used by: integrate.

- Lays down `suite-<group>-<run>`, a detached worktree of the main tree as a builder sees it (HEAD + dirty diff + untracked files, plus the named ignored files such as `.env`), for one step-B run.
- It holds `main-grader.lock` ONLY while it reads main, never for the run, so author RED re-runs and applies go on while a suite runs.
- Prints and logs `SNAPSHOT <path> HEAD <sha> ...` so failures are attributed against that sha.
- The `.streams` input folders are copied file by file (lib `Copy-TreeTolerant`).
- That copy skips writer temp files (`*.tmp.<pid>.<hex>`) and any file that disappears mid-copy, because authors write those folders while the copy runs.
- Exit 5 = `MAIN-GRADER-BUSY`.
- The watchdog keeps the newest ready snapshot while its session holds a live integrator lock and reaps every other one.

## `Start-SuiteRun.ps1`

`Start-SuiteRun.ps1 -Repo -Session [-Group] -Reason nightly|complete|manual [-Wait]`

Used by: integrate, scheduled task.

- Starts one Tier 2 run from `.streams\suites\<G>.run.json` on a new snapshot, records `.streams\suites\runs\run-<G>-<n>.json` and runs `Invoke-SuiteLegs.ps1` detached (`-Wait`: inline).
- `RUN-BUSY` (4) while a run's process lives (each record holds its pid; a dead one is marked `abandoned`, printed `ABANDONED`); `SKIP-NIGHTLY` for a second nightly in one 01:00 window; a nightly that finds a live integrator lock files one stream-integrate item (`YIELDED`, 3); otherwise `LOCK-HELD` (5).
- `complete` moves the integration task to building.
- The record's `groups` lists the run's group plus every other focus group whose non-fix build tasks were all integrated or done when it started (lib `Get-SuiteRunGroups`): the run counts as that Tier 2 for each, so N integrated groups close on one full suite.

## `Add-SuiteRunGroup.ps1`

`Add-SuiteRunGroup.ps1 -Repo -Session -Run -Group [-DryRun]`

Used by: integrate, plan.

- Counts a FINISHED Tier 2 run for one more group: adds it to the record's `groups` when every non-fix build task of the group (lib `Get-GroupBuildRows`: the tasks whose `group` field is the group plus its group set) is integrated or done and landed no later than the run's `startedAt`.
- `ATTACHED`, `ALREADY` (0); `NOT-COVERED <rows>`, `NO-RUN`, `NOT-TIER2`, `NO-GROUP` (2); `RUN-RUNNING` (4).
- The run's attribution is not redone.
- `Start-SuiteRun.ps1` uses the same task rule for a run's `groups`, so a group whose tasks an earlier group pulls forward (empty group set) is covered.

## `Invoke-SuiteLegs.ps1`

`Invoke-SuiteLegs.ps1 -Repo -Session -Run`

Used by: Start-SuiteRun.

- Runs setup and legs (no graders) through `Invoke-IntegratorRun.ps1`, then `Export-SuiteResults.ps1`, the flaky screen (`Invoke-Retest.ps1 -Mode flaky`) and `Register-SuiteFailures.ps1`; a throw there is recorded as `attributionError`.
- The after steps run last, behind the flaky screen, which re-runs on the same snapshot and must still find the web build the legs ran against.
- A `suite-nightly` run hands the integrator lock back when it ends.
- A perf leg (flagged `"solo": true`, or with no flag a name containing `Perf`) runs only on a quiet host (lib `Wait-QuietHost`).
- Quiet means `main-grader.lock` is free, no other testhost, vstest, `dotnet test` or Playwright test process is running, and CPU stays under `STREAM_QUIET_CPU_PCT` (20) for `STREAM_QUIET_WINDOW_SECONDS` (60).
- The wait lasts at most `STREAM_QUIET_MAX_WAIT_SECONDS` (1800).
- A host that never quiets leaves the leg `NOT-MEASURED`: one `leg:<name>` row with outcome `not-measured`, never a failure (perf is a defect only when red alone).
- PERF HOLD: before a perf leg's quiet wait it writes `.streams\runners\perf-hold.json` (`{ pid, until, by, leg }`, lib `Set-PerfHold`; `until` is now plus `STREAM_PERF_HOLD_SECONDS`, 7200) and removes it when the leg ends (`Clear-PerfHold`, in a finally); while the hold stands the quiet wait lasts up to the larger of `STREAM_QUIET_MAX_WAIT_SECONDS` and `STREAM_PERF_HOLD_WAIT_SECONDS` (5400).
- `Invoke-Retest.ps1` holds the same way around a perf leg's re-run.
- A hold whose pid is dead or whose `until` has passed is void (`Get-PerfHold`).
- A perf leg exempt (`leg:<name>` in `exempt.<G>.json`) for every group the run serves is skipped outright: no quiet wait, no perf hold, one `not-measured` leg row, printed `EXEMPT-SKIP`.

## `Export-SuiteResults.ps1`

`Export-SuiteResults.ps1 -Repo -Run`

Used by: legs, retest.

- Per-test results `runs\<run>.results.json` from trx and Playwright json (test, suite, outcome, durationMs, file, head; a Playwright row also `pwProject`, the test's Playwright project name); a leg that crashed with no results is one failed `leg:<name>` row; a perf leg left unmeasured is one `leg:<name>` row with outcome `not-measured`.

## `Invoke-Retest.ps1`

`Invoke-Retest.ps1 -Repo -Session (-Run | -Group) -Mode flaky|fix`

Used by: legs, integrate.

- Re-runs only failed tests: `flaky` on the same snapshot (a pass = flaky candidate in `flaky.json`; two more failures in the next five Tier 2 runs promote it); `fix` = Tier 3 on a new snapshot after its `retestSetup` (else `setup`) steps, the run's `fix` failures no retest has passed AND whose current fix task landed since their last retest, plus fix tasks' impact checks; a fix task RETIRED with no patch counts as landed when it was retired, so its failure re-runs once and a pass clears it; a failure in `exempt.<G>.json` is never re-run; a `fix` retest that would run only impact checks while a failure still waits on an unlanded fix prints `RETEST-NOTHING fix for <run> (only impact checks would run, ...)` and lays no snapshot; a `fix` retest prints `RETEST-TESTS <id>` with the tests it will run before any setup, and a leg field `retestSetup` (setup step names, `[]` = none) narrows its setup: when every leg the retest re-runs or sweeps names one, only those steps run (`SETUP-BY-LEG`, record `setupByLeg`), else the full setup (`SETUP-FULL`); a failure that still fails files the next fix attempt (`REFIX`, up to three); once its legs end (or its setup fails) a `fix` retest runs the run definition's `after` steps; `RUN-BUSY` (4) beside a running run. dotnet `FullyQualifiedName~` filters (never `=`), Playwright escaped `--grep` anchored at the title plus `@tags`; a leg's `retestCommand` overrides.
- A Playwright leg's `retestWholeFile` (a list of Playwright project names) re-runs a failed test of a listed project with no `--grep` (a `retestCommand` gets an empty `{grep}`), in its own batch, so a spec whose tests depend on each other (fleet-stopping teardown) runs whole.
- Every re-run command starts with the leading `$env:NAME = '...';` statements of the leg's own command (all but `PLAYWRIGHT_JSON_OUTPUT_NAME`), so a retest runs in the leg's environment.
- Playwright titles go in batches whose command stays under `STREAM_RETEST_CMD_MAX` (7000; `npx.cmd` passes the line to cmd.exe, whose limit is 8191): batch n > 1 logs `leg.<name>.<n>.txt` into `<runDir>\<name>.<n>` (`{leg}` and `{out}` in a `retestCommand`), and `Export-SuiteResults.ps1` reads each batch's `outDir`.
- A perf leg waits for a quiet host as in a Tier 2 run.
- When the host never quiets, its tests are `NOT-MEASURED`: they leave the retest's `tests` for `notMeasured`, so they are neither a pass nor a strike and file no `REFIX`, and the next retest runs them again without a new fix.
- A retest that measured nothing else has outcome `not-measured`.

## `Register-SuiteFailures.ps1`

`Register-SuiteFailures.ps1 -Repo -Session -Run [-DryRun]`

Used by: legs.

- Attributes failures by the owning task's write set: this or an earlier group = fix task in this group (one per file), except that an owner which is itself a fix task (origin `integration`) that landed AFTER the run (or sweep retest) started is the failure's fix task, with `landedAfterRun`, and no new task is filed: the Tier 3 retest checks its landing; a LATER group = `known-failures.<later>.json`, no task; no owner = one stream-plan item; a test in `exempt.<G>.json` = `exempt`, no task.
- Writes `runs\<run>.attribution.json`.
- A shared run (record `groups`) files each fix in the EARLIEST covered group at or after the owner's group (failure field `fixGroup`, fix id `<fixGroup>.R<n>F<k>`, numbered per group; exemptions read per covered group); `later` means no covered group at or after the owner's.
- A closed covered group never takes a fix task (a full-run failure never reopens a closed group): the earliest OPEN covered group at or after the owner's takes it, else the first open covered group; a frozen group takes none either.
- A closed owner with no open covered group goes to the first group a role works now (lib `Get-WorkedGroup`, the group `Test-GroupClose.ps1` carries to), else it is `unowned`.

## `Test-GroupClose.ps1`

`Test-GroupClose.ps1 -Repo [-Group] [-Session] [-DryRun] [-Unblock] [-Exempt -Reason [-Pending]] [-Impact]`

Used by: integrate, owner.

- The close rule: `CLOSE-OK`, `CLOSE-REFUSED <reason>` lines (exit 1: OPEN-ROWS, NO-TIER2, TIER2-STALE, NOT-ATTRIBUTED, LEG-CRASHED, NOT-MEASURED (a perf leg of the latest Tier 2 run never ran on a quiet host), NON-FIX-AFTER-RUN, NO-TIER3, UNRETESTED, OPEN-FIX, GATES-OPEN; a group with no build task and no fix task, gates and its integration task only, needs no Tier 2 run and closes on its gates as `CLOSE-OK <G> tier2 none`), or `CLOSE-BLOCKED` (exit 3) after three failed Tier 3 fix attempts on one test: group `blocked`, owner asked.
- An open fix task another full run filed (`fullRun` not the close's own evidence run; every `fullRun` task under `-Impact`) does not refuse `OPEN-FIX` while a worked group (released or integrating, not frozen, in an owner-set focus) can take it: `CLOSE-OK` ends `carry <G> <ids>` and `Close-Group.ps1` moves those tasks there, state kept, printed `CARRIED <id> <from> -> <G>` (a full-run failure never holds a close).
- `-Unblock` (owner) restores the group's state, restarts the strikes and files the next fix attempt.
- `-Exempt <fix row id or test name> -Reason '<owner ruling>'` (the owner, or a session relaying a recorded owner ruling) writes that run's matching 'fix' failures into `.streams\suites\exempt.<G>.json`: out of the close rule (CLOSE-OK reads `exempt <n>`), the Tier 3 retest and later attributions; `NO-MATCH` (exit 2) when nothing matches.
- `-Exempt 'leg:<name>'` also takes a perf leg the latest Tier 2 run left `not-measured`: rule 7 (`NOT-MEASURED`) then skips that leg for the group (a speed-benchmark-only miss is approved, with a performance task at the end of the board).
- `-Exempt '<exact test name>' -Pending -Reason ...` records an owner exemption before any finished run has failed the test (`{ run: 'pending', fixTask: '' }`, prints `EXEMPTED-PENDING <G> <test>`; a matching failure takes the normal path; a task-id-shaped value is `REFUSED`, exit 2).
- A shared Tier 2 run (record `groups`) counts for every listed group; rule 4 and `Invoke-Retest.ps1 -Mode fix` count only the failures whose `fixGroup` is empty or this group.

## `Close-Group.ps1`

`Close-Group.ps1 -Repo -Session -Group [-DryRun]`

Used by: integrate.

- stream-integrate step C as a script.
- Closes the group only on `Test-GroupClose.ps1` `CLOSE-OK` and, when the group's integration task has `artifacts.grader`, only once that grader passes on the main tree (`Invoke-Grader.ps1 -Label close`; a failure is `NOT-CLOSED`, exit 1).
- Then in one locked write it sets the integration task and every integrated task `done` and the group `closed`, taking the tasks by their `group` field plus `Get-GroupSet`, never by id prefix (a task moved in by a plan revision keeps its old prefix).
- Logs `decisions.md` and lists the tasks' worktrees as ready to remove.
- `NOT-CLOSED` (1) and `ROW-STATE` (2) write nothing.
- On an already `closed` group it repairs: integrated tasks to `done` (`REPAIRED`), other states reported (`ANOMALY`, exit 2).

## `Register-NightlySuite.ps1`

`Register-NightlySuite.ps1 -Repo [-At 01:00] [-Unregister] [-DryRun]`

Used by: owner (once per host, elevated).

- Registers the Windows scheduled task "Speedy Tier2 nightly <repo>" running `pwsh -File Invoke-NightlySuite.ps1 -Repo <repo>` daily; `-DryRun` prints the exact `exe:` and `args:`.

## `Invoke-NightlySuite.ps1`

`Invoke-NightlySuite.ps1 -Repo`

Used by: scheduled task.

- Runs `Start-SuiteRun.ps1 -Session suite-nightly -Reason nightly -Wait` and appends its output, time-stamped, to `.streams\logs\suite-nightly.txt`; exits with its code.
