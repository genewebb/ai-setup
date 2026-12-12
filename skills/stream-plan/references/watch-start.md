# Start the inbox watch

Start it once per repo, in its own session:

```
/loop /stream-plan inbox repo: {StreamRepo}
```

**Fresh context (preferred).** Instead of `/loop`, run this role from a plain terminal with
`pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Start-StreamRunner.ps1" -Repo {StreamRepo} -Role plan`.
The runner launches a new headless Claude session only when `.streams\inbox\stream-plan.md` holds an actionable item
and no other planner is live; otherwise it shows an idle report and watches the inbox file at no token cost. Nothing
carries over from one unit to the next.

**Watch it live.** Add `-Live` to the runner line to run each unit as an interactive session in the runner's own
terminal, with Remote Control only when the runner line adds `-Remote` (claude.ai/code and the Claude app then list it
under its session id), or `-Stream` for a live text feed of a `-p` session.
