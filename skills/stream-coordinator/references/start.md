# Start stream-coordinator

Read this only to start the role or to change how it runs. A session inside a cycle does not need it.

## Loop

```
/loop 20m /stream-coordinator repo: {StreamRepo}
```

- Run it under `/loop`, not a cron job alone: a session cron job can register and still not fire.
- The loop runs a cycle every 20 minutes, and every cycle works the inboxes (steps 2 and 3), so no plan item waits
  longer than 20 minutes for the coordinator.
- The kit inbox is also worked every 10 minutes by `/loop 10m /stream-kit inbox`.

## Runner (preferred: fresh context)

Instead of `/loop`, run this role from a plain terminal:

```
pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Start-StreamRunner.ps1" -Repo {StreamRepo} -Role coordinator
```

The runner launches a new headless Claude session only when its gate finds work:

- an open `owner-answers` item, whatever else is live;
- an open kit or plan inbox item with no live kit runner or planner to take it (the coordinator has no inbox of its
  own);
- free RAM under 6 GB (memory pressure);
- a change in the status flags since the last look;
- the first review after the runner starts;
- the periodic review every 2 hours (`STREAM_COORDINATOR_REVIEW_SECONDS`).

Otherwise it shows an idle report and watches its inbox file at no token cost. Nothing carries over from one unit to
the next. Each runner session gets its session id and the headless rules in its system prompt.

## Watch it live

- Add `-Live` to the runner line to run each unit as an interactive session in the runner's own terminal.
- Add `-Remote` to `-Live` for Remote Control: claude.ai/code and the Claude app then list the session under its
  session id.
- Use `-Stream` instead of `-Live` for a live text feed of a `-p` session.

Under `-Live` the session ends the cycle with one call to `mcp__stream-unit__unit_done`, as the headless rules say. A
session without that tool (a `/loop` session, `-p`) ends the cycle without it.
