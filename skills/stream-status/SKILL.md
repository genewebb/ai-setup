---
name: stream-status
description: v0.9. Stream kit skill 5 of 5, the status page and the watchdog. It runs unattended every 15 minutes and never prompts, and works its own inbox at least every 10 minutes. It reads .streams\ and republishes one live status page per repo (groups, tasks by state, claims, the owner queue, ETA, open inbox items per inbox), then prints a 7-line terminal summary that opens with a heartbeat line (session working, own inbox count). As the watchdog it breaks stale claims and a dead integrator lock so work flows again. Each cycle it works its own inbox (.streams\inbox\stream-status.md) within its write rules and scans every inbox for stuck items. Use for /stream-status (run under /loop 15m), /stream-status once, and /stream-status inbox (run under /loop 10m: works its own inbox every 10 minutes).
---

# stream-status

Skill 5 of the stream kit. It is the owner's window onto the streams, and the watchdog that keeps them from stalling on
a dead session. Every status run is unattended and never prompts.

## Start

```
/loop 15m /stream-status repo: {StreamRepo}
/loop 10m /stream-status inbox repo: {StreamRepo}
```

Start both in the same session. The full cycle works the inbox too (step 3), so the second loop is only needed when
the full cycle runs less often than every 10 minutes. At 10 minutes or faster, start the first loop alone.

Preferred: `Start-StreamRunner.ps1 -Repo {StreamRepo} -Role status` runs the full cycle as scripts and launches a
session only for an open item in the own inbox, as `/stream-status inbox`. Read
[references/runner.md](references/runner.md) to start, watch or change the runner.

Use the `session: <id>` of the start prompt (`<role>-<8 hex>`) on every script call. Without one in the prompt, make one.
Scripts are in `${CLAUDE_SKILL_DIR}\..\stream-kit\scripts\`.

## Inbox watch

`/stream-status inbox repo: <repo>` runs ONLY step 3 (**Own inbox**), by the same contract and the same write rules.
It keeps the own inbox worked at least every 10 minutes whatever the cycle interval: a request to break a dead claim
that waits a full 15-minute cycle, plus the time it took to arrive, keeps a builder or author idle for most of an hour.

1. Read the open items with `Get-InboxItems.ps1 -Skill stream-status -Open`.
2. Work every open item oldest first: take it, act within the [Rules](#rules), then close it (`done` or `declined`)
   or forward it. Every item taken is closed in the same cycle.
3. Print the heartbeat line, then one line per item handled: id, the action, the result.

It does not run the watchdog, rebuild the page or print the other terminal lines; the next full cycle does those and
reports the items this cycle closed.

## Heartbeat

Every status run (each full cycle and each inbox watch) checks its own inbox and reports the count: the owner must be
able to tell a working status session with an empty inbox from a dead one, and a silent run reads as a dead one.

- Count with `Get-InboxItems.ps1 -Skill stream-status -Open` (it prints `NONE` when there are none): run it at the
  start for the items **open at start**, count the items this run closed (`done`, `declined` or `forwarded`) as
  **handled**, and run it again at the end for the items **open now**. Read the file every run; never carry a count
  over from an earlier run.
- Print it as the FIRST line of the run's output, before anything else:
  `status <session> working | tick <local time> | own inbox: <N> open at start, <H> handled, <R> open now`.
  Local time is the host's local zone, never a UTC `Z` stamp.
- Print it even when nothing else happened. An inbox watch with no open item prints only this line.
- When `Get-InboxItems.ps1` throws or exits non-zero, print `status <session> working | tick <local time> | own
  inbox: UNREADABLE (<first error line>)` and carry on with the rest of the run. An unreadable own inbox is never
  reported as 0.
- Pass the same counts to the page as `-InboxLine "own inbox: <N> open at start, <H> handled, <R> open now"`, so the
  page shows the same numbers as the terminal.

## One cycle

Work is offered from the FOCUS SET only: the tasks whose effective group is a focus group, plus every unlanded task
they depend on, transitively (`lib\Streams.ps1` `Get-FocusSet`). The board flags a pulled task of an unlisted group as
`FOCUS-PULL`, and its dependency flags are `DEP-REVIEW` and `DEP-MOVED`. A claim that reads NONE means the focus group
has nothing for you now; never look for work in a later group, and never file an author or build inbox item about a
later-group task (`Send-InboxItem.ps1` refuses it: NOT-FOCUS). `Integrate-Patch.ps1` prints NOT-FOCUS for a built
later-group task and leaves it built.

1. **Read** `tasks.json` without the lock, plus `.streams\owner\*.md`, `.streams\integrator.lock`, the newest
   `.streams\logs\`, and every inbox in `.streams\inbox\`.
2. **Watchdog.** Run `Invoke-Watchdog.ps1 -Repo <repo> -Session <id>`. A claim is stale when its `beat` is older than
   its role's limit. The script breaks what is past its limit:

   | What | Limit | Action of the script |
   |---|---|---|
   | author claim | 30 min | Clears the claim. The task stays `planned`. |
   | build claim | 45 min | Clears the claim, sets the task back to `ticketed`, lists the old worktree in `owner\worktrees.md`. |
   | integrator lock | 20 min | Deletes `integrator.lock`. The next `/stream-integrate` session takes over. |
   | orphan (`building`, no claim) | 45 min | Sets the task back to `ticketed`, lists any worktree in `owner\worktrees.md`. |
   | inbox hold (`taken`) | stream-author 30, stream-build 45, stream-integrate 20, stream-plan, stream-status and stream-kit 30, owner-answers 60 min | Re-appends the item as an `open` line that says the watchdog re-opened it. |

   - Every break appends task history (by the status session, with the stale beat) and one `decisions.md` line.
   - A claim whose beat is fresh is not broken, however long its task has run, except by the script's two own rules:
     the claim of a runner unit that has ended, and an author claim with no progress.
   - Taking a held item over by hand is not a substitute for the release.
   - A `JUNK` or `WARN` note prints after the action lines and is not an action, so it never appears in
     `decisions.md`: carry it into the cycle summary and file an inbox item if it is still there next cycle.
   - Read [references/watchdog.md](references/watchdog.md) when a watchdog action needs explaining or an item
     questions one (orphan, released hold, reaped or KEPT worktree).
3. **Own inbox.** Work the open items in `.streams\inbox\stream-status.md`, oldest first, by its contract (the header
   at the top of the file is the source of truth):
   - Take it with `Set-InboxItem.ps1 -Skill stream-status -Id <id> -By <session> -Status taken` (exit 8 = someone
     else has it), act, then close it with `-Status done` (with the result) or `declined` (with the reason).
   - Within status's rules, it can act on these:
     - **Break a claim.** Break it only if its beat is past the limit. A fresh claim is declined: "beat N min,
       limit M".
     - **Keep a claim.** Add a note to the report that says not to break it early. The limits still apply.
     - **A page or report change.** Change what the page or the terminal lines show. Read
       [references/page.md](references/page.md) and [references/forecast.md](references/forecast.md) first.
     - **A stale-state cleanup note.** Add a line to `owner\worktrees.md` or `decisions.md`.
   - Anything else (work such as a task, ticket, grader, patch, commit, or kit-script change) goes to the inbox that
     owns it, with `-Status forwarded -ForwardTo <skill>`, which writes the `forwarded` line here and the same id as
     a new `open` line there.
   - Finish every item you take within the cycle, so a `taken` line never outlives a cycle.
4. **Inbox scan** (report only). `Get-InboxItems.ps1 -All -Json` lists every item in every inbox with its status, age
   and limit. `Get-StreamStatus.ps1` already counts the open items per inbox (its `inbox:` line) and flags every item
   left open or taken longer than its inbox's limit (table in step 2). The flag gives the id, inbox, status, age and
   ask.
5. **Flag** (report only): a task `building` or `ticketed` past 2x its estimate; a group `blocked`; a role with
   claimable work but no live session seen in the last hour (for example "3 tasks ticketed, no builder running");
   inbox items past their limit (step 4); owner items waiting.
6. **Page.** `Build-StatusPage.ps1 -Repo <repo> -Session <id> -WatchdogLine "<line>" -InboxLine "<line>"` renders
   `.streams\status.html` from the `Get-StreamStatus.ps1 -Json` model and mirrors it to `{StatusPageDir}\status.html`
   (when the machine profile sets that row) and to each path in `.streams\status-mirror.txt`. That is the whole page
   step; nothing else is needed for the link to update.
   - The mirror is the board's permanent address. Its fixed URL is in `.streams\status-url.txt` and does not change.
   - Do NOT make a published artifact the board's link: an artifact is private to the account that published it, so
     its URL dies the moment the owner's account changes. Publish one only when asked for a shareable copy, and never
     write its URL into `status-url.txt`.
   - A mirror that cannot be written is reported and does not fail the cycle; the file in `.streams\` is the product.
   - The design lives in `status-page-head.html` beside the script. Edit that, not the renderer, to change the look.
   - 6b. **Cost.** Run `Get-StreamCost.ps1 -Repo <repo>` then `Build-CostPage.ps1 -Repo <repo> -Session <id>`: no
     model call, no reading of the ledger. Print the `COST` line in the terminal summary. `NO-SUMMARY` or a thrown
     parse is a kit inbox item, never a stalled cycle.
   - 6c. **Priority.** Run `Build-PriorityPage.ps1 -Repo <repo> -Session <id>`. It writes `.streams\priority.html`
     (mirrored to `{StatusPageDir}\priority.html`, link in `.streams\priority-url.txt`). Print its `PRIORITY-PAGE`
     line in the terminal summary.
   - 6d. **Archive, once a day** (the first cycle after 00:00 UTC): `Archive-TaskHistory.ps1 -Repo <repo> -Session
     <id>`. It moves the history of `done` tasks older than 7 days to `.streams\archive\` (the tasks stay on the
     board) and `decisions.md` lines older than 14 days. Print its `ARCHIVED` line.
7. **Terminal**: seven lines (`Get-StreamStatus.ps1` for the terminal lines):
   - the heartbeat line (see [Heartbeat](#heartbeat));
   - groups, each with its state and its predicted finish, then the board's;
   - counts by state bucket, `ticketing` included (a bucket, NOT a task state: see
     [references/forecast.md](references/forecast.md));
   - the owner queue size;
   - open inbox items per inbox, plus the count past their limit;
   - watchdog and own-inbox actions;
   - the page link, read verbatim from `.streams\status-url.txt`. Never print an artifact URL here.
8. When every group is `closed`, publish a final page and stop the loop.

## Rules

- Writes ONLY:
  - claim breaks, and the state rollback that goes with each, through the lock;
  - `integrator.lock` removal;
  - `.streams\status.html`, `.streams\status-url.txt`, `.streams\status-mirror.txt` and the mirror targets they name;
  - the page itself, plus `owner\worktrees.md` and `decisions.md` lines for its own actions;
  - appended event lines in `inbox\stream-status.md`;
  - one appended `open` line in another inbox for each item it forwards, and one for each dead hold the watchdog
    releases in any inbox.
- Inbox lines are append-only and go only through `Send-InboxItem.ps1` and `Set-InboxItem.ps1`, which lock the file.
- Never creates, re-plans or closes tasks. Never touches the main tree, a worktree, a patch, a ticket or a grader.
- Never removes a worktree.
- Never acts on another role's inbox item: it only counts and flags it. Status acts only on `stream-status.md` and
  only reads the other inboxes. The one exception is the watchdog releasing a dead hold, which returns the item to
  its own inbox and decides nothing about the ask.

## References

- [references/runner.md](references/runner.md): read to start, watch or change the status runner, or to add a lesson.
- [references/watchdog.md](references/watchdog.md): read when a watchdog action needs explaining or an item questions one.
- [references/page.md](references/page.md): read before changing the page or the terminal lines, or to say what the page shows.
- [references/forecast.md](references/forecast.md): read before changing, or to explain, the `ticketing` count or a predicted finish.
