# Rare outcomes of Commit-AdhocChange.ps1

Steps 7, 8 and 9 are the steps of "One request" in `SKILL.md`.

| Outcome | Meaning and next step |
|---|---|
| `LANDED <Id> <sha>` | HEAD already holds the change. The script added `Landed: <sha>` to the request file. Go to step 9. |
| `REBASE <Id>` | Main moved under the change. In the worktree: `git stash push --include-untracked`, `git switch --detach <main HEAD sha>`, `git stash pop`. Resolve any conflict, re-run step 7, then run step 8 again. |
| `DIRTY <Id> <paths>` | Another change to those paths is uncommitted on the main tree. If the integrator is mid-apply, wait 5 minutes and retry. If the paths stay dirty, ask the owner. |
| `ADHOC-BUSY <Id> ...` | The locks were not free within 30 minutes; the line names the lock and its holder. Tell the owner and offer to retry. |
| `NOTHING <Id>` | The worktree has no change. Check that you edited the worktree, not the main tree. |
