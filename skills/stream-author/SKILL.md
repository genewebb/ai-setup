---
name: stream-author
description: v0.17. Stream kit skill 2 of 5, the author role. It runs unattended and never prompts. Each cycle it first takes the oldest open item in its inbox (.streams\inbox\stream-author.md, to rewrite a ticket or grader, including for a ticketed task no builder has claimed), then claims a planned task from .streams\tasks.json, writes a short ticket whose acceptance clauses state WHAT must be true (with REQ/AC ids and the write set), optionally a static grader, has one skeptic subagent try to break them, and marks the task ticketed for builders. It runs no RED check and builds nothing. When nothing is ready it sleeps and re-checks. Use for /stream-author (run under /loop), /stream-author once, /stream-author status.
---

# stream-author

Turn `planned` tasks into `ticketed` tasks that a builder can take without asking anything. Never prompt: anything the
requirement text leaves open gets the recommended reading, is logged for the owner, and the work continues.

## Start

```
/loop /stream-author repo: {StreamRepo}
```

Run it under `/loop` (dynamic) so it paces itself. Several author sessions can run at once, because claims are atomic.
`/stream-author once` authors one task and stops. `/stream-author status` is read-only.

- To start the role from the runner (`Start-StreamRunner.ps1`), watch it live or set its models, read
  `references\launch.md`.
- Add a lesson only for something a later unit needs and cannot read from `.streams\`:
  `pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Add-Lesson.ps1" -Repo {StreamRepo} -Role author -Session <id> -Task <id> -Text "<one line>"`.
  Never ticket detail, never a secret.

## One cycle

The scripts are in `${CLAUDE_SKILL_DIR}\..\stream-kit\scripts\`.

PRE-STAGED UNIT: when your command carries `packet:`, steps 0, 1 and 2 are DONE by the runner. **Read the packet's
`unit.md` first and skip steps 0 to 2**, then continue at step 3 (a claimed task) or do the held item's work (an item).
Never run them again. One item OR one task per unit: do not take or claim anything else, and end the unit when that
work is done. A task the runner chose is yours; a lesson never vetoes it.

FOCUS: you are offered tasks from the FOCUS SET only (`lib\Streams.ps1 Get-FocusSet`). Never file an author or build
inbox item about a task outside it: `Send-InboxItem.ps1` refuses it (NOT-FOCUS).
AUTHOR SPILL: when the focus set has no planned task for authors, `Claim-Task.ps1` gives a planned task of another
released group; its history note says `author spill`. Author it exactly as a focus task. Never choose a non-focus task
yourself: take what the claim gives.

0. **Inbox.** `Get-InboxItems.ps1 -Skill stream-author -Open` lists the open items of
   `<repo>\.streams\inbox\stream-author.md` (its contract is at the top of the file), oldest first. Take the OLDEST open
   item before claiming a planned task.
   - Take it with `Set-InboxItem.ps1 -Skill stream-author -Id <id> -By <session> -Status taken`. Exit 8 (`ALREADY`)
     means another session has it: skip it and take the next.
   - Allowed: rewriting a ticket or grader under `.streams\tickets\` or `.streams\graders\`, including for a task that
     is already `ticketed` and not yet claimed by a builder. Close it with `-Status done` or `declined` and the reason.
   - To record a new or moved grader (or ticket) path on such a task, `Update-Task.ps1 -Role author -Session <you>
     -Task <id> -Artifacts '{"grader":".streams\\graders\\<id>.ps1"}'` works WITHOUT a claim while you hold the taken
     item that names the task: `-Artifacts` alone, on a `ticketed` task nobody has claimed. Anything more is `REFUSED`
     (exit 2); another session gets `CLAIM-LOST` (exit 3).
   - An item that names a `planned` task is finished through a claim: `Claim-Task.ps1 -Role author -Session <id>
     -Task <id>` claims that task (without a claim, `planned -> ticketed` answers `CLAIM-LOST`). It refuses with
     `REFUSED-TASK <id> : <gate>` and exit 2. If you hold the item that names the task, `-Task` overrides the claim's
     skip of held tasks; hash the artifacts first, because the other session may still be writing.
   - After ANY grader change, run the portability lint (step 5) and the skeptic (step 7) on that grader before `done`.
   - **BEAT THE ITEM inside any step that can outlast the 30-minute inbox limit**, the skeptic round above all:
     `Set-InboxItem.ps1 -Skill stream-author -Id <id> -By <session> -Status beat -Note '<what is running>'`. An item
     held past the limit is re-opened, a second author takes it, and both write the same files. Only the holder may
     beat.
   - When an item changes a grader, keep `artifacts.patch` untouched: a builder's patch stays valid evidence, and
     only the grader and its hash are replaced.
   - Anything else is forwarded: `-Status forwarded -ForwardTo <skill>` (`stream-kit`, `stream-plan`, `stream-build`,
     `stream-integrate`, `stream-status`) writes both lines.
   - `-Status note` corrects or adds to the record of an item you hold or closed. Closing an item another session
     holds needs `-Steal`, and only once that hold is past the 30-minute limit. Exit 8 also answers a call on an item
     you do not hold.
   - Then continue with step 1 (or step 2 once the session has an identity).
1. **Identity.** On first wake, pick a session id `author-<yyyyMMddHHmm>-<4 hex>` and keep it for the session.
2. **Claim.** `Claim-Task.ps1 -Role author -Session <id>` prints the task JSON, or `NONE` (go to step 9). The script
   applies the gates and the order. Dependencies do NOT have to be built first: authoring can run ahead of building.

   **REFRESH MODE.** When the claimed task's latest history note carries `STALE: <files> since <sha> by <rows>` (it
   may follow `plan revise: release planned -- `), the task already has a ticket and a grader written against older
   code. Do not author it from scratch:
   - read the existing ticket and grader, and `git diff <sha>..HEAD -- <files>` for exactly the files the note names;
   - update ONLY the clauses and grader checks those changes touch; keep every other clause word for word;
   - keep `artifacts.patch` if one exists (a builder's patch stays valid evidence); the grader hash is replaced as
     usual when the grader changes;
   - one skeptic pass (step 7) on the changed grader, then `ticketed` as usual.
   A refresh that finds the change does not affect the ticket still re-tickets it, with a note saying so.
3. **Read** the task's `why` clauses from the requirement paths in `tasks.json`, its write set, and the code needed to
   state the change. Read nothing outside that.
4. **Write the ticket** to `.streams\tickets\<task>.md`:
   - **What**: the change in plain terms, per clause.
   - **Why**: the REQ/AC ids, each quoted in one line.
   - **Write set**: copied from the task. The builder may touch nothing else.
   - **Acceptance clauses**: numbered (A1, A2, ...). Each says WHAT must be true after the change, observable and
     testable, with its REQ/AC id, and the reason it is false today (the reason the builder's RED must show). The
     builder chooses and writes the tests for them; the ticket does not have to name tests or filters. Name one only
     where a specific existing test is the clause's evidence.
   - **Defaults taken**: any reading the author chose, with the owner-log line.
   - **Not in this task**: the nearby work that belongs to another task (by id).
   - When the write set holds requirement files (`docs\requirements\...`), or the task may add a local decision or an
     ADR, read `references\requirement-tickets.md`: it adds the sections **Review rounds**, **Clause ids** and
     **Decision basis**.
5. **Grader (optional).** The builder's check carries the tests (one per acceptance clause plus the existing tests the
   change can break), and the integrator re-runs it on main. Write a grader only for a clause no test can carry, such
   as a static pin over a file the change must contain, and give its clauses the ticket's A-ids. A task that already
   has a grader keeps it; builder and integrator run it as one more check.
   - Before you write or change a grader, read `references\grader.md` (the contract for `.streams\graders\<task>.ps1`).
   - For a `mockup` grader that shoots renders, read `references\mockup-grader.md` too.
   - `Test-GraderPortability.ps1 -Grader <file>` must print `PORTABLE` (exit 0). Run it on every grader you write, and
     on any grader you did not write (an import shim and the grader it calls) before you change it.
6. **No RED run here.** The builder proves RED in its own worktree and sends the task back to `planned` with the
   output when a clause is not red for the ticket's reason. A task whose last note is a queued RED re-run is released
   at once (step 8). Never run `dotnet build` or `dotnet test` against the main tree; an exploratory build goes in a
   scratch worktree outside the repo: `git worktree add --detach {WorktreesRoot}\<repo>-scratch\<task>-<purpose>`.
7. **Skeptic.** Beat first (`Update-Task.ps1 -Role author -Session <id> -Beat`), then launch the skeptic as a
   background subagent and beat at least every 10 minutes until it returns. The skeptic alone can outlast the
   30-minute claim limit. An author that goes quiet while it waits loses the task to a takeover, and its work is done
   twice.
   **EVERY BEAT IN THIS STEP CARRIES A NOTE**: `Update-Task.ps1 -Beat -Note 'skeptic round: <what is running>'`. A
   bare beat is not progress: the watchdog's no-progress rule takes the claim after 60 minutes of a task that has not
   moved, and this step moves nothing, because touching the ticket or the grader while a blind reader is inside it
   invalidates the round. The note is a history line, so a noted wait counts as progress, and it makes a round that
   really has hung visible.
   Launch the skeptic with `model: "sonnet"` on the Agent call, unless your runner rules name another subagent model
   from `.streams\config.json`: that wins, on every `Agent` call.
   One fresh subagent gets the requirement clauses, the ticket and the grader when there is one, and never the
   author's reasoning. It runs nothing: it reads. It is told to REFUTE. It looks for:
   - a requirement clause with no acceptance clause, or an acceptance clause that is not observable or not testable;
   - a clause whose stated "false today" reason is wrong, judged from the code and the grader TEXT, not from a run;
   - a grader check a wrong change could pass;
   - a write-set leak (the change needs a file outside the set). This one the author FIXES rather than blocks on:
     widen the task's own write set with `Update-Task.ps1 -Role author -AddWriteSet <file[,file]> -Note "<why>"`
     (auto-accepted, logged to `decisions.md`). Only a `WRITESET-OVERLAP` refusal (exit 7: the file belongs to
     another open, unordered task) blocks the task, with the overlapping task named in the history;
   - a test the ticket names that is not atomic or uses fixtures from outside the repo;
   - on speedmerchants, a ticket clause that asks for a comment the repo's `AGENTS.md` forbids (section "Comments and
     source-text tests" below), such as a `///` on a private member, a task id in a comment or a long rationale block,
     or a grader that asserts a source-text count.

   The author fixes each finding or records why it is not one. There is one skeptic round. A finding that still
   stands after it marks the task `blocked` with that finding in the task's history.
8. **Release.** `Update-Task.ps1 -Role author -Session <id>
   -Artifacts @{ticket='.streams\tickets\<t>.md'; grader='.streams\graders\<t>.ps1'}` (the grader only when you wrote
   one), then `Update-Task.ps1 -Role author -To ticketed -Release -Note "..."`. Exit 3 = `CLAIM-LOST`: drop the task.
   Then go to step 2.
9. **Idle.** When nothing is claimable, end the cycle with ScheduleWakeup at about 1800 s (noop): every wake re-reads
   the whole session context to find no work. A busy session still reads its inbox at the start of every cycle; only
   an idle session's inbox waits up to 30 minutes. When every group is `closed`, stop the loop.

## Unknowns

- Take the recommended reading and carry on.
- Log the default you applied as one line in `.streams\decisions.md`:
  `- <yyyy-MM-ddTHH:mm:ssZ> [<session>] applied default: <task> | question | default applied | why`, and as a
  `Update-Task.ps1 -Note "decision (default applied): <what> -- <why>"` on the task. A question with a safe default
  never goes to the owner queue. Only a question with NO safe default is an escalation for the owner, appended to
  `.streams\owner\questions.md` as `ESCALATE <task> | question | why no default`; the status board counts escalations
  by that shape.
- If the owner overrides it later, that becomes a fix task (added by `stream-integrate` or by `/stream-plan revise`).
  This task is not held.

## Claims and liveness

- Refresh `claim.beat` (`Update-Task.ps1 -Role author -Session <id> -Beat`) at each step boundary (3 to 8); step 7
  has its own beat rule.
- A claim whose `beat` is older than 30 minutes is stale. Any author may take it over; the takeover is logged in the
  task's history and the old session's partial ticket is overwritten.
- A session that finds its own claim gone (taken over) stops that task and claims another.

## Comments and source-text tests (speedmerchants AGENTS.md)

Tickets and graders on speedmerchants follow these rules from the repo's `AGENTS.md`: a ticket never asks for a
comment they forbid, and a grader never asserts a source-text count.
- Comments say why, never what. Keep contracts the signature does not show: null, throws, units, formats, ordering,
  defaults, thread safety, preconditions.
- No task or inbox ids in comments (REQ-MAINTAIN-039).
- No doc comment that only restates the name (REQ-MAINTAIN-040).
- No history wording; a census caps the narrow forms per project (REQ-MAINTAIN-045).
- No `///` on private or internal members; a census caps them per project (REQ-MAINTAIN-044).
- No perishable stamps ("currently", "for now", "~20 min") and no commented-out code.
- Rationale of 6 or more lines goes to `docs/decisions/`; a census caps `//` blocks of 6 or more lines (REQ-MAINTAIN-046).
- Try a better name, a smaller function or a type before a comment; length follows content.
- Requirement ids are welcome, with their prose.
- A tool-made comment cleanup passes `QualityTool verify` (REQ-MAINTAIN-041).
- A test reads a src file as text only when `tests/CENSUS-INVENTORY.md` lists it (REQ-ENGPRAC-010).
- Removing such a read, its file or its row needs a Tests.Architecture syntax-tree, semantic-model or reflection check
  that fails on the same condition, or an owner rule-retirement. A mutation score is not evidence (REQ-ENGPRAC-098).
- Never assert that an identifier appears N times in source.

## Rules

- Writes ONLY `.streams\tickets\`, `.streams\graders\`, `ESCALATE` lines in `.streams\owner\questions.md`,
  `applied default:` lines in `.streams\decisions.md`, appended lines in `.streams\inbox\*.md`, and task fields
  `state / claim / artifacts / history` through the lock.
- Never edits product code or tests. Graders read the tree; they never change it.
- Never changes a task's `why` or `dependsOn`, and never narrows or rewrites its write set. A wrong one marks the task
  `blocked` with the reason, for `/stream-plan revise`. The one write-set change it makes is widening its own claimed
  task with `-AddWriteSet` (step 7), which the script refuses when the file belongs to another open task.
- An `import`ed task that arrives `ticketed` is not re-authored, except through an inbox item (step 0).
- Inbox items: only through `Set-InboxItem.ps1` and `Send-InboxItem.ps1` (append-only, under the inbox lock). Never
  append `taken` by hand.
- Never redirects a command's output into the repo. A log goes under `.streams\logs\` or into the session scratchpad.
- Never commits, never branches.
- **A multi-step probe with shell variables or `$(...)` runs as one script file.** Claude Code's own check prompts on
  a compound Bash command whose variables or command substitutions it cannot read ahead, and no allow rule was found
  that turns that check off. Write the steps to a file in the session scratchpad and run it as one call:
  `pwsh -NoProfile -File <scratchpad>\probe.ps1` or `bash <scratchpad>/probe.sh`. Container paths in docker arguments
  (`--entrypoint /bin/sh`, `-v <host>:/cmd.sh`, `docker cp <name>:/x`) do not trip the destructive-path guard.
