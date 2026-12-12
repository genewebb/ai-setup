# stream-status: what the page shows

Read this before an inbox item changes the page or the terminal lines, or to answer a question about what the page
shows. `Build-StatusPage.ps1` renders it; the design is in `status-page-head.html` beside the script.

On a stream host the `StatusPageDir` row of the machine profile is the folder IIS serves, so the page has a fixed URL.
With the row blank, `.streams\status.html` is the only copy.

The page shows:

- top tiles: the task total, one per state bucket (`ticketing` included), the **pending owner-question
  count**, which links down to the list, and the **predicted finish for the whole board**. The question count is the
  one number on the page only the owner can move, so it sits above the fold rather than four sections down; a question
  answered in place with a leading `RESOLVED` token drops out of it.
- the **Priority categories** table, one row per group in the owner's order, with a **predicted finish** per group
  beside the counts: the work left, the measured rate, and the date.
- each group with its state, a progress bar of task states, its predicted finish, and, under it, the work left,
  the measured rate, the earliest the dependency chain allows, and the downstream chain;
- a task table: id, title, state, claim holder with beat age, estimate against elapsed, and the latest history note;
- the **Owner queue**: open questions with the default applied, gates waiting (with their links), worktrees ready to
  remove, and uncommitted integrated work (the tasks integrated since the last commit, so the owner knows what a
  commit would hold);
- **Inboxes**: the open item count per inbox (every inbox, zeros included), and one row per flagged item. The row
  gives the id, inbox, status, age against the limit, and the ask.
- the watchdog actions, own-inbox actions and flags from this cycle;
- which role sessions have been seen (the latest claim or beat per role).

`Build-PriorityPage.ps1` also records the focus group's milestones M1-M3 on its activation record.
