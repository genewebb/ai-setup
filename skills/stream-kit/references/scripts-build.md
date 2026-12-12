# Scripts: worktrees, patches and graders

Contents: `New-TaskWorktree.ps1`; `Remove-TaskWorktree.ps1`; `Export-TaskPatch.ps1`; `Restore-TaskPatch.ps1`; `Invoke-Grader.ps1`; `Test-GraderPortability.ps1`.

## `New-TaskWorktree.ps1`

`New-TaskWorktree.ps1 -Repo -Task -Session [-WorktreeRoot]`

Used by: build.

- Detached worktree, with a base of HEAD + the dirty diff + untracked files + the patches of built dependencies.
- Records `base.deps` (`<patch leaf>:<hash>` per stacked dependency patch), which `Integrate-Patch.ps1` compares at landing (`BASE-STALE`).
- While `main-grader.lock` reads `<task> main <pid>` and `.streams\main-pending.json` names that task's patch (written by `Integrate-Patch.ps1` after its apply, removed when the drain ends; lib `Get-GradePendingPatch`), the base is laid beside the grade with that patch reversed out of the copied dirty tree, and the holder is re-read after the copy, so a builder never inherits or strips a patch still being graded on main.
- A dependency patch that no longer applies on top of the ones stacked before it (two built dependencies with no edge between them, both appending to a composition file or `ids.yaml`) is merged by its added lines (lib `New-CompositionMergedPatch`, ORDERED-BY-MERGE, as `Integrate-Patch.ps1` merges it on main) into `<Logs>\<task>.<leaf>.merged.patch`, with a `MERGED dependency patch` note; `base.deps` still names the dependency's own patch, and anything else that fails to apply still fails the base.
- An EMPTY dependency patch (a docs task that changed no file) is not applied: an `EMPTY dependency patch` note, still recorded in `base.deps`.
- A dependency whose `artifacts.patch` names a file that holds no diff (a no-code task's verdict tests note) is skipped the same way: a `NO-DIFF dependency artifact` note, still in `base.deps`.
- Such a non-`.patch` artifact never reads as drift at landing (`Get-DependencyBaseDrift`, `BASE-STALE`) while the task's artifact still holds no diff, wherever it lives and however it is edited.

## `Remove-TaskWorktree.ps1`

`Remove-TaskWorktree.ps1 -Repo -Session (-Task or -Path) [-BuildOutputOnly] [-Label] [-Reason]`

Used by: status, coordinator.

- Releases a worktree and writes the `owner\worktrees.md` line.
- Refuses while the task holds a live BUILD claim.
- `-BuildOutputOnly` keeps the tree and deletes only `bin` and `obj` that sit BESIDE a project file: matching the name alone would also hit a package's own executables, and a directory a compiler holds open is reported as kept, never as a failure.

## `Export-TaskPatch.ps1`

`Export-TaskPatch.ps1 -Repo -Task -Worktree [-OutFile]`

Used by: build, coordinator (salvage).

- Saves the patch (new, changed and deleted files).
- Exit 2 lists `OUTSIDE` files that are not in the write set.
- Exit 3 lists `COMPOSITION-EDIT` lines: a composition file shared ORDERED-BY-MERGE with an unordered open task takes appended lines only (lib `Get-CompositionEditRefusals`; a salvage `-OutFile` export is never refused).

## `Restore-TaskPatch.ps1`

`Restore-TaskPatch.ps1 -Repo -Task -Worktree`

Used by: build.

- Lays a bounced task's kept patch on a fresh worktree: `APPLIED` (0), `NO-PRIOR` (1), `CONFLICT` (2, nothing written).

## `Invoke-Grader.ps1`

`Invoke-Grader.ps1 -Repo -Task -Root [-Label] [-Only grader|check] [-ExpectRed] [-TimeoutSeconds] [-CensusPaths] [-BeatSession]`

Used by: build, integrate.

- CENSUS: when `.streams\config.json` names `"census": { "script", "paths" }` and the changed paths (`-CensusPaths`, else the worktree diff plus untracked, else the kept patch) match `paths`, the repo census script runs as a third script (not with `-Only` or `-ExpectRed`); its identity part reads `census:<hash>`, and a `FAIL <id>` listed in `.streams\suites\census-baseline.json` is rewritten `BASELINE <id>` and does not fail the run.
- Runs the task's builder CHECK (`artifacts.check`: clause tests plus impact tests) and its author GRADER (`artifacts.grader`, optional) into one log, check first, failing when either fails; the identity line reads `<check>+<grader>`.
- `-Only` runs one of them (the builder's RED before any edit is `-Only grader`); `NO-GRADER` (exit 4) when neither exists.
- It runs the scripts with `STREAM_TASK` and `STREAM_SINCE_UTC` set, logs the output and ends the log with `GRADER sha <hash> since <t>`.
- With `-ExpectRed` it is the RED check.
- A run against the main tree holds `.streams\main-grader.lock` (one main build at a time); exit 5 = `MAIN-GRADER-BUSY`.
- A beating run (`-BeatSession`) has a wall-clock limit, `-TimeoutSeconds` (else the task's `artifacts.timeoutSeconds`, 1 to 86400, which the integrator's main grade honors too; else `STREAM_GRADER_TIMEOUT_SECONDS`, else 3600): past it the grader's process tree is ended and the run is `GRADER-TIMEOUT`, exit 8, never RED; `Integrate-Patch.ps1` treats it as an environment failure (`RETRY`).
- Its child runs `-NonInteractive` with stdin read from an empty file, so a prompt for input cannot wait for ever.
- Each run redirects the child into files of its own (`<log>.<pid>-<hex>.part/.err/.in`), reads them with FileShare.ReadWrite and never writes them after the child exits, so a process the grader started that outlives it (an MSBuild node, a web host) and still holds them cannot fail the next run of that task; such leftovers are deleted by a later run once free.

## `Test-GraderPortability.ps1`

`Test-GraderPortability.ps1 -Grader`

Used by: plan (import), author.

- Flags a grader (and the grader a shim calls) that compares file times, reads MyLoop row state, leaves `-Since` unset, pins a commit id or reads git history (`COMMIT-PIN`), names a rooted data path, a drive letter or UNC prefix, an absolute `.loop` path included (`OUTSIDE-TREE`), delegates to an absolute `.ps1` that is not there (`DEAD-DELEGATE`), or splits a trx `testName` on `(` without trimming it (`UNTRIMMED-TESTNAME`), or compares a `reqtools render` output with no `Source repository` mask (`RENDER-STAMP`: the render stamps the HEAD sha and `(dirty)`, so a whole-text compare passes in a worktree and fails on main).
- Exit 0 = `PORTABLE`.
