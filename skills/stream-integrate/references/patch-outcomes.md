# Integrate-Patch.ps1 outcomes in detail

Read this when an outcome line needs explaining, for example to answer an inbox item about a bounced task. `Integrate-Patch.ps1` does every step below itself; never repeat one by hand.

## Before the apply

- **BASE-STALE**: the builder's base stacked its built dependencies' patches and recorded their hashes (`base.deps`). A dependency that bounced and was rebuilt since landed a DIFFERENT patch, so this task's verifier graded against code that is not on main even when its own patch still applies. The task goes to `ticketed` with the patch kept; the next build restores it on the true base (`Restore-TaskPatch.ps1`) and re-verifies.
- **BOUNCED**: a task with neither a check (`artifacts.check`) nor a grader cannot be verified on main.

## The apply check (`git apply --check --binary`)

- **Clean**: the patch is applied.
- **Not clean, composition files only (`MERGED <id> <files>`)**: when every failing section is a composition or registration file whose hunks only add lines, the script re-inserts the added lines beside the unchanged lines around them on main and applies, grades, reverses and commits `.streams\patches\<id>.merged.patch` instead. A changed or removed composition line, a missing or ambiguous anchor, or a conflict in any other file is still a REBASE; the note says why the merge was refused.
- **Not clean, empty stray files (`STRAY-EMPTY <id> <files>`)**: a 0-byte UNTRACKED file in the main tree at a path the patch creates is moved to `.streams\stray\<id>-<stamp>\`, never deleted, and the check re-run. When the patch then applies, the script logs `decisions.md` and goes on with the apply; when it still does not apply the files are put back and the usual REBASE / MERGED path follows.
- **Not clean (`REBASE`)**: the task goes back to `ticketed` with the note `rebase: base moved` and a history entry. A builder rebuilds it on a fresh worktree, starting from the kept patch (`Restore-TaskPatch.ps1`). The old worktree stays listed for the owner.

## The checks on the main tree (through `Invoke-Grader.ps1`)

The builder's check (`artifacts.check`: its clause tests plus the existing tests it chose as the change's impact) and the author's grader, when the task has one, run into one log. Either failing is a FAIL.

On a FAIL the script decides whether the grader or the code is wrong, then reverses the patch (`git apply -R`, followed by `git update-index -q --refresh`):

- **SUSPECT** (grader defect): every clause red on main passed in the builder's worktree log (`<task>.grader.wt.txt`) under the same grader (`GRADER sha`), and main held exactly the worktree's content for the patch's files. A clause like that cannot pass after any `git apply` (file times, tree-local state). The task goes to `planned` with the patch kept, and an `applied default:` line goes to `decisions.md`, never the owner queue: the default is already applied. An author writes a portable grader; the builder then lays the kept patch down and re-verifies, and does not rebuild.
- **CHECK-SUSPECT**: the same evidence on a task graded by its check alone (`artifacts.check`, no `artifacts.grader`). An author may not edit a check, so the task goes to `ticketed` with the patch kept and a `check-suspect:` note naming the check: a builder fixes the check (the ticket's READ-FIRST line, if any), never the product. No owner question.
- **REVERSED** (code defect, or not provably the grader): the task goes to `ticketed`, and the note says which test failed (a clause that also failed in the worktree, a changed grader, differing content, or a gone worktree). The patch stays as the builder's starting point.

## Batch drain

`BATCH-RED <ids> (red: <id>); draining singly` means the batch was reversed with no state written and the first task then drained alone. The task that turned the batch red joins no later batch while its patch is unchanged (`.streams\suites\batch-red.json`), so it drains singly next.
