# stream-status: what the watchdog does and why

Read this when a watchdog action needs explaining, or when an inbox item questions one. `Invoke-Watchdog.ps1` does all
of it; the session only runs the script and reports its lines. Limits are in step 2 of `SKILL.md`.

## Orphan

An **orphan** is a task left `building` with no claim. Breaking claims does not reach it: a session can move a task
to `building` without ever holding one (an integrator running a group's suites does exactly that), and a claimless
task is invisible to every claim rule, so nothing else would free it. Its age runs from the move INTO `building`,
not from the newest note stamped `building`, because a plan revise written while it sits there must not reset the
clock or take the blame.

## Inbox hold

An **inbox hold** is an item left `taken` by a session that has stopped working. A hold writes nothing after its
`taken` line, so from the inbox file alone a session deep in one long item and a session that died an hour ago read
the same. The board settles it: the holder's last write to `tasks.json`, from history or a claim beat, or its last
event on another inbox item, is the evidence it is alive, and a holder that has written inside the limit keeps its
hold however old the `taken` line is.

Releasing re-appends the item as an `open` line with a fresh timestamp and the ORIGINAL kind, task, ask and evidence.
The line names the watchdog re-open and the silent holder in its `from` field and in front of the ask, so the next
taker reads the same ask, task and evidence and knows to check for finished work first. The release itself is recorded in
`decisions.md`. Taking an item over by hand is not a substitute: a hand rescuer can die holding the item too.

## Worktrees, temp and junk

The script SALVAGES before it reaps: a worktree whose task has not landed has its content exported and attached as the
task patch first, and a worktree whose work falls outside the write set is kept and reported as KEPT. Besides stale
claims, the integrator lock, dead inbox holds and the worktree reaper, it sweeps the HOST temp folder and reports
untracked junk left in the repo root.
