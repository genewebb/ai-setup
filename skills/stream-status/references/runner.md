# stream-status: the runner

Read this to start, watch or change the status runner. A session the runner launches gets these rules in its system
prompt and does not need this file.

## Start

Instead of `/loop`, run this role from a plain terminal:

```
pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Start-StreamRunner.ps1" -Repo {StreamRepo} -Role status
```

The runner runs the tick itself, as scripts, with no model call. On each tick (default every 300 s) it runs
`Invoke-Watchdog`, `Get-StreamStatus`, `Build-StatusPage`, `Get-StreamCost` + `Build-CostPage`, `Build-PriorityPage`,
`Archive-TaskHistory` (first tick of each UTC day) and `Activate-Group` for a focus group without an activation record,
and prints one `STATUS-TICK` heartbeat line. A script that fails prints `TICK-FAILED` and files a stream-kit `bug` item
once.

A Claude session is launched only when `.streams\inbox\stream-status.md` holds an open item, as
`/stream-status inbox`, so the model works only the inbox, never the page. Nothing carries over from one unit to the
next. The `/loop` form still works.

## Rules the runner gives each session

Each runner session gets its session id and the headless rules in its system prompt:

- run one cycle;
- never call ScheduleWakeup;
- never end the turn while its own work is still running;
- start anything that must outlive the session (an integrator suite, a drain) detached with `Start-Process`.

The session id is chosen by the tab launcher so the cost ledger can find the transcript.

## Watch it live

Add `-Live` to the runner line to run each unit as an interactive session in the runner's own terminal, with Remote
Control only when the runner line adds `-Remote` (claude.ai/code and the Claude app then list it under its session
id), or `-Stream` for a live text feed of a `-p` session. Under `-Live` the cycle ends with one call to
`mcp__stream-unit__unit_done` (outcome `built`, `ticketed`, `planned`, `integrated`, `done`, `idle`, `blocked` or
`failed`, and a one-line note), made only after every result of the cycle is written under `.streams\`; the session
then exits by itself. A session without that tool (a `/loop` session, `-p`) ends the cycle without the call.

## Lessons

A runner session starts empty, so it reads `.streams\lessons\status.md` before it claims or takes work: one line per
lesson from earlier units of this role. Add one only for something a later unit needs and cannot read from `.streams\`:

```
pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Add-Lesson.ps1" -Repo {StreamRepo} -Role status -Session <id> -Task <id> -Text "<one line>"
```

Never ticket detail, never a secret.
