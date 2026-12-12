# Plan stand-in (step 3)

Read this when no planner is live and the coordinator acts as planner on open `stream-plan` items or blocked tasks.

- Take every item with `Set-InboxItem.ps1 -Status taken` before touching its task.
- For each file an item names, find its owners: open tasks whose write set holds it, with their state and dependsOn.
  Then decide the order:
  - A file owned only by an `integrated` or `done` task needs no order.
  - For a file owned by a chain (for example T010 > T100 > T101 > G6.T019), insert the task where the item says the
    change belongs. The task after the new one gains a dependsOn on it.
  - Earlier groups go before later ones unless the item says otherwise.
  - Adding a dependsOn that would close a cycle means another task's dependency was only there to order edits to a
    shared file. Find that edge (read the dependent task's title), move it, and reorder the chain in the same batch.
- Put every change for one coordinator cycle into ONE `Revise-Task.ps1 -File` batch. It refuses the batch, writing
  nothing, when the result is unordered; read the `REFUSED` lines and fix the batch.
- Release: `auto` sends a blocked task with a ticket and a grader to `ticketed`, otherwise to `planned`. Use `keep`
  when the item asks to wait, for example "until G3.T079 is ticketed". Put the release condition in the note, and
  release the task on a later coordinator cycle when the condition holds.
- A follow-up task an author asks for (a file or requirement outside the current task):
  - Add it with `Add-Tasks.ps1 -Role plan -File`. It needs why ids from the requesting task (or the requirement the
    item names), a write set, targeted tests, dependsOn, and estMinutes (change + 25 overhead).
  - Add it to its group's integration task's dependsOn.
  - When its files are unknown, give it the core files and say in the title that the builder widens onto the rest.
    `-AddWriteSet` accepts files owned by landed or dependency tasks.
- Correct any title the change makes false.
- Close each item with the decision. `Revise-Task.ps1` and `Add-Tasks.ps1` write the `decisions.md` line of their
  batch.
