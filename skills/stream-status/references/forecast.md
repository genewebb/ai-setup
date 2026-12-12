# stream-status: the ticketing bucket and the predicted finish

Read this before an inbox item changes how the page or the terminal counts tasks or dates groups, or to explain a
count or a date to the owner. Both are computed in `Get-StreamStatus.ps1` and only rendered by the page, so the
terminal line and the page can never disagree.

## Ticketing

`ticketing` is a bucket the page and the terminal count, and it is NOT a task state: nothing writes it to
`tasks.json` and no skill moves a task into it.

A task an author is writing the ticket for stays `planned` until the ticket and grader are released, so without the
bucket it reads exactly like a task nobody has touched: four authors working and four authors dead draw the same
picture. `ticketing` is that stage, derived from the claim:

- state is `planned`, AND
- the claim's role is `author`, AND
- the claim's beat is inside the author limit (30 min), by `Test-ClaimLive`.

It is carved OUT of `planned`, never added beside it, so the tiles, the group bars and every total still add up to the
task count. A STALE author claim is deliberately excluded: the watchdog is about to clear it, and counting it would
report a dead session as work in progress, which is the exact failure this metric exists to expose.

Each task in the model carries `bucket` (the bucket the page draws) and `ticketing` (the boolean). A ticketing task's
elapsed time runs from `claim.at`, not from a state move, because it has not moved state at all. A ticketing task is
also out of the author demand count, so the board does not say "4 tasks waiting for author" about four tasks that are
being written at that moment.

## Predicted finish

Every group carries a predicted finish date, and the board carries the latest of them.

- **Work left** is the sum of the estimates on the group's tasks that are not `integrated` or `done`.
- **Rate** is measured from this board, never assumed: the tasks that FIRST reached `integrated` or `done` inside a
  trailing window, divided by that window's LIVE hours, then priced at the mean estimate of the tasks still to go. It
  therefore already carries the number of sessions actually running, the rework, the reaped worktrees and the short
  idle gaps. Nothing about capacity is entered by hand.
- **Outages are taken out.** An outage is a gap between two consecutive pieces of board activity (working-role
  history, claim `at`/`beat`, the integrator lock beat; `status-*` lines excluded) longer than 120 min; the part past
  120 min is subtracted from the window, because a night with every session dead otherwise prices each group as if
  the outage would repeat. The limit sits well above the 45 min build claim limit because beats are not recorded in
  history and a lightly staffed board lands about hourly. The silence from the last activity to now is never subtracted (the
  "no session seen" flag reports it), so the date reads as "if sessions keep running". The model carries
  `outageHours` and `liveHours`.
- **In focus order.** Only the focus group(s) (`Get-FocusGroups`) are worked; every other open group is frozen,
  so its own rate measures the freeze, not capacity. A focus group is dated from its own history, capped at the
  **focus pool**: every focus task to go divided by the focus groups' combined tasks/h. A group newly added to the
  focus is dated from the pool, not from its frozen past. The groups after the focus are **queued**: each starts when
  the one before finishes (board order) and is priced at that focus rate times its own count of tasks to go. The
  model carries `dating` (`focus`, `queued`, `closed`).
- **Window.** The window starts at 24 h and widens (48, 72, 168 h) until it holds at least 3 completions: a 24 h
  window over one task prices a whole group off that task. Widening with few completions lowers the rate, so the
  error leans late.
- **Floor.** The date is held at or after `Get-UpChainMinutes` for the group: the longest chain of unlanded work it
  sits on top of, dependencies in other groups included. `Get-ChainMinutes` is the DOWNSTREAM chain and must never
  be used to date a group: it can read the same for every group, whatever work each has left.
- **No rate, no date.** A group with no completion in the widest window is reported undated, with the reason. It is
  also flagged, and the board date names it as not covered.
- **The board date is the last queued group's finish**: the focus groups run concurrently and the queued groups one
  after another, so the latest group date is that sequential finish. The board rate is the focus rate, never a sum of
  every group's own rate. A queued group behind an undated focus is undated and named.
