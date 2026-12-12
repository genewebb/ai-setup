# Gates (owner, no prompt)

Read this for `/stream-integrate gate <task> pass|fail "<note>"`, or for an inbox item about a gate.

- Each `gate` task is listed in `.streams\owner\gates.md` with what to look at and where (a link or route).
- The owner runs `/stream-integrate gate <task> pass|fail "<note>"`.
  - **pass**: set the gate `done` (`Update-Task.ps1 -Role integrate -To done`).
  - **fail**: turn the note into a fix task, added with `Add-Tasks.ps1 -Role integrate`. Its write set comes from the mockup or code task the gate follows. That task has usually landed, so the fix is chained after it. If the group's integration task is already `done`, `Add-Tasks.ps1` reopens it (`ticketed`, prints `REOPENED`), and a `closed` group goes back to `integrating`. A Tier 3 retest (`Invoke-Retest.ps1 -Mode fix`) then runs after the fix lands, before the group can close.
- A gate never stalls other tasks, including the suites. It only holds the group's close.
