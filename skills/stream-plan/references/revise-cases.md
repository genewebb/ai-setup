# Rare revise cases (`Revise-Task.ps1`)

## Move a task to another group

Move it with `-Group <id>` or a `"group"` field in the batch, and move the integration edge in the SAME batch: the old
group's integration task drops the task from `dependsOn`, the new group's adds it. Otherwise the batch is refused with
`GROUP-WIRING`. The task KEEPS its id (G3.T149 in G1 is still G3.T149), because every ticket, grader, patch, verdict
and inbox item already cites it. `Revise-Task.ps1` refuses every other bad move with an `UNKNOWN-GROUP` or `GROUP-*` line.

## Retire a blocked task withdrawn as superseded

Use `-Release retire -Note '<why>'` in the same batch that empties its write set and drops it from every open task's
dependsOn (its integration task included). The task goes `done` with a `retired` record; the board counts it as
`retired`, never as blocked or landed. `Revise-Task.ps1` refuses anything else with a `RETIRE-*` line. A task already
`done` as a withdrawal (never integrated, no patch, not a gate or integration task) takes the same call and is marked
retired in place (`RETIRED ... (backfill)`).
