# Inbox items

Read this when an inbox item is open for the builder or held by you, or before you release a task while a detached
run you started still runs.

## Working an item (step 0)

- Take the item with `Set-InboxItem.ps1 -Status taken`. Exit 8 (`ALREADY`) means another builder has it: skip it. Do
  the work, then close it with `Set-InboxItem.ps1 -Status done` or `declined` and the result or reason.
- **Allowed actions, and only these:**
  - **Resume or rebuild a named task.** Act only when this session holds that task's claim, or the task is claimable
    under step 2's gates. `Claim-Task.ps1 -Task <id>` claims that task when it passes the same gates as the sort, so a
    named task can be built under its item. A task whose stale claim the watchdog has broken is `ticketed` again and
    passes. A refusal prints `REFUSED-TASK <id> : <gate>` with exit 2: then leave the item `open` and build what a
    plain claim returns. After the claim, run the normal cycle (steps 3 to 8) on the task.
  - **Reuse a task's kept patch** (`artifacts.patch`, or the file under `.streams\patches\`) as the start of a
    rebuild, then grade and verify as in steps 4 to 7.
  - **Check a built-but-not-integrated patch** for a builder-side bug. Apply it to a fresh detached worktree, run
    its grader there, and read the diff. Save the log to `.streams\logs\` and the finding to `.streams\verdicts\`.
    Append `done` with the result. A confirmed defect needs the integrator to hold the patch back, so it is also
    `forwarded` to `stream-integrate`'s inbox with the evidence path.
- Never touch the main tree. An item that asks for anything outside the write rules (main file, section Rules) is
  forwarded with `Set-InboxItem.ps1 -Status forwarded -ForwardTo <skill>`, which writes both lines.

## A task released while a detached run it started still runs

A task released while a grader, build or suite that outlives the unit still runs must not be claimed by the next
builder at once. Before the release move:

1. File a `stream-build` item naming the task:
   `Send-InboxItem.ps1 -To stream-build -From <session> -Kind request -Task <t> -Ask "poll <log path>, PID <pid>"`.
2. Take it (`Set-InboxItem.ps1 -Status taken`).
3. Hold it: `Set-InboxItem.ps1 -Status held -Until <expected end plus a margin, UTC>`.

A held item parks its task from the claim sort until its `until` passes. Then it reads open, and the next build unit
takes it, reads the log and claims the task with `Claim-Task.ps1 -Task <t>` (which overrides the skip).
