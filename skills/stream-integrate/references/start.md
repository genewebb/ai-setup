# Starting stream-integrate

Read this when starting the role or choosing a runner flag. A running cycle does not need it.

## Runner (preferred: fresh context per unit)

From a plain terminal:

```
pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Start-StreamRunner.ps1" -Repo {StreamRepo} -Role integrate
```

The runner launches a new headless Claude session only when its gate finds work:
- an open inbox item;
- a built focus task the drain can apply;
- a focus group in `integrating`;
- this runner's own integrator lock still beating (a suite or drain in flight).

Otherwise it shows an idle report (why idle, when it looks again) and watches `tasks.json` and its inbox file at no token cost. Nothing carries over from one unit to the next.

Flags on the runner line:
- `-Live`: each unit runs as an interactive session in the runner's own terminal.
- `-Remote` (with `-Live`): adds Remote Control; claude.ai/code and the Claude app then list the session under its session id.
- `-Stream`: a live text feed of a `-p` session.

## Loop

```
/loop /stream-integrate repo: {StreamRepo}
```

A `/loop` session has no `unit_done` tool: it ends each cycle with the status report and `ScheduleWakeup`.
