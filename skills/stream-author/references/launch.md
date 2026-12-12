# Launching stream-author from the runner

Read this when you start the author role by hand, watch it live, or set its models. A unit that is already running
does not need it: the runner puts the unit's rules in its system prompt.

## Runner (preferred: fresh context per ticket)

Instead of `/loop`, run the role from a plain terminal:

```
pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Start-StreamRunner.ps1" -Repo {StreamRepo} -Role author
```

- The runner starts a new headless Claude session for every unit, so nothing carries over from the last one's context.
- It launches only when there is something to take: an actionable inbox item, or a task the claim would offer.
  Otherwise it watches `tasks.json` and the role's inbox file at no token cost and looks again when either is written.
- It does steps 0 to 2 itself before it starts the unit: it takes the oldest actionable inbox item in the session's
  name OR claims the next task with `Claim-Task.ps1`, and writes a PACKET under `.streams\units\<session>\`:
  `task.json` (the task) and `unit.md` (the held item, the task summary and artifact paths, the STALE note, requirement
  excerpts per `why` id, and the lessons). The unit's command then ends with `packet: <path to unit.md>`.
- A runner session starts empty, so it reads `.streams\lessons\author.md` (one line per lesson from earlier units of
  this role) before it claims or takes work; in a pre-staged unit the packet holds the lessons. The unit's rules say so.
- The unit's rules also give the session its id and the headless rules: run one cycle, never call ScheduleWakeup,
  never end the turn while its own work is still running, and start anything that must outlive the session detached
  with `Start-Process`.

## Watch it live

- `-Live` runs each unit as an interactive session in the runner's own terminal. The cycle then ends with one call to
  `mcp__stream-unit__unit_done` (outcome `built`, `ticketed`, `planned`, `integrated`, `done`, `idle`, `blocked` or
  `failed`, and a one-line note), made only after every result of the cycle is written under `.streams\`; the session
  then exits by itself.
- `-Remote` (with `-Live` only) turns Remote Control on: claude.ai/code and the Claude app list the unit under its
  session id.
- `-Stream` gives a live text feed of a `-p` session.
- A headless unit (no `-Live`) ends its turn with the last line `UNIT-OUTCOME: <outcome>`, as its rules say. A `/loop`
  session ends the cycle at step 9.

## Models are configuration

`.streams\config.json` (written by the runner with empty fields the first time) sets per role, or for every role, the
unit's `model`, its `subagentModel` (the skeptic), `effort` and `promptCacheTtl`. The runner reads it before every
unit, so an edit takes effect at the next unit.
