# Stuck-flow actions (step 4)

Read this when step 4 finds stale work to salvage or build starvation.

## Salvage stale work

1. Check `git -C <worktree> diff --stat` and `git ls-files --others --exclude-standard`.
2. If there is real work and every changed file is inside the write set, run
   `Export-TaskPatch.ps1 -Repo -Task -Worktree`, then
   `Update-Task.ps1 -Role plan -Artifacts @{patch='.streams\patches\<task>.patch'} -Note 'salvaged <session> worktree ...'`.
3. A salvage that also sends the task back to `ticketed` passes `-Cause salvage` on that move.

The next builder applies the kept patch with `Restore-TaskPatch.ps1` (build step 3b) and does not start over.

## Build starvation

Claim the one task under the lock with a session `build-sup-<ts>`, then launch ONE background Agent with a bounded
prompt:

- finish that task from its existing worktree, following the stream-build SKILL steps 3b-8;
- beat every 10 minutes;
- use a blind foreman-verifier;
- never commit, never touch the main tree outside `.streams\`;
- release to `ticketed` if a verifier cannot be launched.
