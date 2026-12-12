# Starting and running the builder role

Read this when you start the role or choose how it runs. A unit that is already running does not need it.

## Start

```
/loop /stream-build repo: {StreamRepo}
```

**Fresh context (preferred).** Instead of `/loop`, run the role from a plain terminal:

```
pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Start-StreamRunner.ps1" -Repo {StreamRepo} -Role build
```

The runner starts a new headless Claude session for every unit, so nothing carries over from the last one's context.
Each runner session gets its session id and the headless rules in its system prompt:

- run one cycle;
- never call ScheduleWakeup;
- never end the turn while its own work is still running;
- start anything that must outlive the session (an integrator suite, a drain) detached with `Start-Process`.

The runner launches only when there is something to take: an actionable inbox item, or a task the claim would offer.
Otherwise it watches `tasks.json` and the role's inbox file at no token cost, and checks again when either is written
or every `-IntervalSeconds` (default 300).

## Watch it live

- `-Live` runs each unit as an interactive session in the runner's own terminal. The unit ends with one call to
  `mcp__stream-unit__unit_done` (main file, section "The unit"), and the session then exits by itself.
- `-Remote`, with `-Live` only, turns Remote Control on: claude.ai/code and the Claude app then list the unit under its
  session id.
- `-Stream` gives a live text feed of a `-p` session.

No reported outcome backs the runner off. Only a non-zero exit, a CLI error with no outcome, a rate limit, or
`NO-RESULT` / `TIMEOUT` with no result does.

## Pre-staging

Before it starts a unit, the runner takes the oldest actionable inbox item in the unit's session name OR claims the
next task with `Claim-Task.ps1`. For a claimed task it lays the worktree (`New-TaskWorktree.ps1`), proves the author
grader RED on the fresh tree (`Invoke-Grader.ps1 -Only grader -Label red -ExpectRed`), restores a kept patch
(`Restore-TaskPatch.ps1`) and grades a restored one (`-Label wt`). A task that is not red goes back to `planned` with
the evidence, and no unit is started. The runner writes the packet under `.streams\units\<session>\`: `task.json` and
`unit.md`. The main file says what a unit does with it. When that unit ends, the runner starts the next one at once.
When a unit dies mid-build, the runner exports its worktree to the task's patch before it releases the claim, so the
next build restores it.

## Focus is configuration

The owner names the focus group(s) in `.streams\config.json` as `"focus": { "groups": ["G4"] }` (one or more). An
empty list means the first unclosed group in board order. The focus set also holds every unlanded task the focus work
depends on, whatever its group; the board flags such a task of an earlier open group `FOCUS-PULL`.
`Integrate-Patch.ps1` prints `NOT-FOCUS` for a built task outside the focus and leaves it `built`.

## Models are configuration

`.streams\config.json` (written by the runner with empty fields the first time) sets per role, or for every role, the
unit's `model`, its `subagentModel` (the verifier), `effort` and `promptCacheTtl`. The runner reads it before every
unit, so an edit takes effect at the next unit.
