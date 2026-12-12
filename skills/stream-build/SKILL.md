---
name: stream-build
description: v0.26. Builder role of the stream kit (skill 3 of 5). Turns ticketed tasks from .streams\tasks.json into built tasks, unattended and without prompting. Each cycle it works the oldest actionable item in its inbox (.streams\inbox\stream-build.md), then claims a task and builds it in its own detached git worktree with no branch and no commit. It proves RED before coding, writes one test per acceptance clause plus the existing tests the change can break as a runnable check, exports a patch limited to the write set, and has a blind verifier subagent try to refute the work before the task is marked built. Use when asked to build ticketed stream tasks, to run or check the builder role on a repo, or to work a stream-build inbox item, and for /stream-build (run under /loop), /stream-build once and /stream-build status.
---

# stream-build

Turn `ticketed` tasks into `built` tasks: a verified patch that the integrator applies to the main tree. Never prompt,
never commit, never branch, never touch the main tree.

## Read when needed

Each file is in this skill's `references\` folder. Read one only in the case its line names.

- `runner.md`: you start this role or choose how it runs (`/loop`, `Start-StreamRunner.ps1`, `-Live`, `-Remote`,
  `-Stream`, `.streams\config.json`).
- `inbox-items.md`: an inbox item is open for you or held by you, or you are about to release a task while a detached
  run you started (a grader, build or suite) still runs.
- `in-place-and-mockup.md`: the task's kind is `mockup`, or its write set lies ENTIRELY under `.streams\`.
- `requirement-tasks.md`: the patch edits requirement files (`docs\requirements\...`), the task is a requirement
  review-fix task, or the patch adds a local decision or an ADR.
- `fix-task-sweeps.md`: the task has `origin` integration (a fix task `<G>.R<n>F<k>`) and its write set touches
  `src/Web/Documentation/**` or `tests/Tests.E2E/helpers/**`.
- `host-failures.md`: a build or test failure blames the host or the toolchain (`MSB3021`, "not enough space on the
  disk", `CS2012`, a missing assert method, package, `using` or project reference).

## Auto-accept

The owner auto-approves the builder's recommendations and adjusts anything at manual testing. Whenever the ticket
leaves something open, pick the option you would recommend, record it, and carry on:

- **An unstated decision or an ambiguous clause** (naming, a message wording, which of two readings, an edge case the
  ticket did not cover, a follow-up the ticket asks to file): take the recommended reading. Record one line with
  `Update-Task.ps1 -Note "decision (auto-accepted): <what> -- <why>"` and add it to the verdict request (step 7) so the
  verifier grades against it.
- **The change needs a file outside the write set**: widen the write set with
  `Update-Task.ps1 -Role build -AddWriteSet <file[,file]> -Note "<why>"`. It writes the task and a `decisions.md` line.
  Exit 7 (`WRITESET-OVERLAP`) means another open task owns that file; only then is the task marked `blocked` with
  "write set needs <file> (owned by <task>)".
- **A dependency already met the ticket** (every clause test passes before any implementation in step 4b): still
  `blocked` with "already met", because there is nothing to build. Claim the next task at once.
- **A verifier finding that is advice, not a defect** (a style note, a follow-up, a cosmetic point): accept the
  verifier's recommendation if it is inside the write set and cheap, otherwise log it as a follow-up; neither blocks
  `built`.

Auto-accept does **not** cover what the builder cannot fix by choosing: a grader or ticket that is wrong (the task
goes back to `planned` with the reason), a second verifier FAIL, and anything destructive (removing a worktree,
deleting data outside a test's own temp folder), which stays the owner's call.

## The unit

- **Pre-staged unit.** When your command ends with `packet: <path to unit.md>`, the runner has DONE steps 0 to 3b and
  4a. Read `unit.md` first: it holds the held item, the task summary and artifact paths, the worktree path, the RED
  and restore results, and the lessons (`task.json` beside it is the task). The task is claimed by your session and
  `building`, the worktree is laid, RED is on record. Never run those steps again. Continue at 4b (or where the
  packet's restore result says), or do the held item's work. One item OR one task per unit: do not take or claim
  anything else, and end the unit when that work is done.
- **No `packet:`** (a `/loop` session, a plain `once`): do every step yourself. A runner session first reads
  `.streams\lessons\build.md`, one line per lesson from earlier units of this role.
- **End of a `-Live` unit.** Call `mcp__stream-unit__unit_done` once, only after every result of the cycle is written
  under `.streams\`, with a one-line note and an outcome: `built`, `ticketed`, `planned`, `integrated`, `done`, `idle`,
  `blocked` or `failed`. The outcome is the state the cycle left the task in: a verifier FAIL that sends the task back
  is `ticketed`, a task parked on an owner or planner question is `blocked`. `failed` is for a cycle that could not
  finish (a script or tool broke, the work could not be saved). A session without that tool ends the cycle as its
  rules say.
- **Lessons.** Add one only for something a later unit needs and cannot read from `.streams\`:
  `Add-Lesson.ps1 -Role build -Session <id> -Task <id> -Text "<one line>"`. Never ticket detail, never a secret.
- **Models.** When your rules name a subagent model, put it on every `Agent` call, whatever step 7 says.
- Several builder sessions can run at once, each in its own worktree. `/stream-build once` builds one task and stops.

## One cycle

FOCUS: `Claim-Task.ps1` offers tasks from the FOCUS SET only: the tasks of the focus group(s), plus every unlanded task
their work depends on, whatever its group. So a claim may hand you a task of a group the owner did not list: it is a
dependency of focus work, build it. A claim that reads `NONE` means the focus has nothing for you now; never look for
work in another group, and never file an author or build inbox item about a task outside the focus
(`Send-InboxItem.ps1` refuses it: NOT-FOCUS). Builders never spill outside the focus; only authors do.

SPILL TICKET: a task with a `spill` field was ticketed before its group was focus, against main at `spill.base`.
Before coding it, run `git -C <repo> diff --name-only <spill.base> HEAD -- <write set>`. Any file listed (the claim
also warns `STALE-TICKET <id>`) means the ticket may cite code that has moved: re-read the ticket and grader against
the current files. When they no longer fit, release the task with a note and file a `stream-author` item to refresh
it; never build against a ticket you know is wrong.

0. **Inbox.** List open items with `Get-InboxItems.ps1 -Skill stream-build -Open` (the inbox contract is at the top of
   `<repo>\.streams\inbox\stream-build.md`). When one is open, read `references\inbox-items.md` (the allowed actions,
   and only those) and take the **oldest open item this skill can act on** before claiming anything in step 2: take
   it with `Set-InboxItem.ps1 -Status taken` (exit 8, `ALREADY`, means another builder has it: skip it), do the work,
   then close it with `-Status done` or `declined` and the result or reason. No such item: go straight to step 1.
1. **Identity.** Use a session id `build-<yyyyMMddHHmm>-<4 hex>`, kept for the session. A runner names it for you.
2. **Claim.** `Claim-Task.ps1 -Role build -Session <id>` prints the claimed task, now `building`, or `NONE`. It picks
   the task and enforces every gate: state `ticketed`, kind `code`, `docs` or `mockup`, no live claim, every
   `dependsOn` task `built`, `integrated` or `done`, group released and in the focus set.
3. **Worktree.** `New-TaskWorktree.ps1 -Task <t> -Session <id>` lays a detached worktree with the whole base staged
   (main's uncommitted diff, its untracked files, the patches of dependencies that are `built` but not `integrated`),
   records the base fingerprint and prints the worktree path. Your change is exactly what is left unstaged.

   **3b. Kept patch.** A task that bounced back (rebase, grader red on main, grader-suspect, or `BASE-STALE`) keeps
   `artifacts.patch`. When the task has an author grader and no `artifacts.red` yet, run step 4a on the fresh worktree
   BEFORE the restore, because step 4a needs a tree with no edit in it. Then run
   `Restore-TaskPatch.ps1 -Task <t> -Worktree <path>` before anything else:
   - `APPLIED` (exit 0): the earlier work is now this build's change, and its RED is already on record
     (`artifacts.red`). Run `Invoke-Grader.ps1 -Label wt`: PASS goes straight to step 6 and then verify; FAIL continues
     at step 5, building on top of it. A kept patch whose task has no `artifacts.check` gets one written now (step 4b,
     minus the RED run, which the kept patch makes impossible; say so in the test record).
   - `NO-PRIOR` (exit 1) or `CONFLICT` (exit 2): nothing was written; build as usual from step 4.
4. **RED, first, in the worktree.** The worktree is private, so RED needs no lock.
   - **4a. The author's grader, before ANY edit** (only when the task has `artifacts.grader`; `NO-GRADER`, exit 4,
     means it has none: skip 4a):
     `Invoke-Grader.ps1 -Task <t> -Root <worktree> -Only grader -Label red -ExpectRed -BeatSession <id> -BeatTask <t>`.
     Every clause must fail for the ticket's stated reason. If a clause passes, or fails for another reason (a build
     error elsewhere, a different message), make NO edit: send the task back with
     `Update-Task.ps1 -Role build -To planned -Release -Artifacts @{red='.streams\logs\<t>.grader.red.txt'} -Note "builder RED refused (origin: builder RED, IN-20261002160453-ce2a): <clause>: <what the output shows> - evidence .streams\logs\<t>.grader.red.txt"`,
     one history note naming the clauses, then claim the next task.
   - **4b. Clause tests, RED before implementing.** Write or select ONE test per acceptance clause (A1, A2, ...), and
     write nothing else yet. A new test file outside the write set is added with `-AddWriteSet` (Auto-accept). Then
     write `.streams\checks\<t>.ps1`, the task's check. Its contract is the grader contract: `param([string]$Root)`,
     one `PASS <id>` or `FAIL <id>: <reason>` line per entry, exit 0 only when all pass, runs in any tree, never a
     whole suite, PORTABLE under `Test-GraderPortability.ps1`. It runs:
     - one entry per clause, `A<n>`, its test by filter;
     - one entry per IMPACT test, `I<n>`: every EXISTING test that covers the files you will change (their own test
       classes, tests of the callers, tests that pin the same strings or types). Choose them now, from the write set
       and the code, and say why each was chosen;
     - for a fix task that touches the paths named under "Read when needed", the static sweeps of
       `references\fix-task-sweeps.md`, as `I` entries.

     Record it with `Update-Task.ps1 -Artifacts @{check='.streams\checks\<t>.ps1'}`, then run
     `Invoke-Grader.ps1 -Only check -Label red-check -ExpectRed` with `-BeatSession -BeatTask`. Every `A` entry must
     fail for its clause's reason; `I` entries pass (they guard existing behavior). A clause test that already passes
     means the clause is met or the test is wrong: fix the test, or mark the task `blocked` "already met" when every
     clause is.
   - Record the RED evidence:
     `Update-Task.ps1 -Artifacts @{red='.streams\logs\<t>.grader.red.txt,.streams\logs\<t>.grader.red-check.txt'}`.
     Each log ends with its `GRADER sha`, so the verifier and the integrator see what was red and under which scripts.
5. **Build.** Implement the ticket inside the write set. Run `Invoke-Grader.ps1 -Root <worktree> -Label wt`, which
   runs the check and, when the task has one, the author's grader, until it PASSES: every clause test and every impact
   test green, in the worktree only. Do not run whole suites and do not run other tasks' graders; the suites run once
   at group close. If the build shows an impact you did not foresee, add that test to the check (an `I` entry) and
   say why. Never weaken, skip or delete an existing test to get green. Every open choice is auto-accepted and noted
   on the task; never wait on one.
   - **Census.** When `.streams\config.json` names a `census`, a `-Label wt` run whose worktree diff touches its
     `paths` also runs the repo's census script. A `FAIL CENSUS-<id>` line is your change's: fix it before hand-off,
     the same as a red clause. A `BASELINE CENSUS-<id>` line was red on main already and is not yours.
6. **Patch.** Run `Export-TaskPatch.ps1 -Task <t> -Worktree <path>`. It writes `.streams\patches\<task>.patch` and
   refuses a patch that is empty, leaves the write set or breaks the append-only rule (section Scripts).
   - A file it lists as `OUTSIDE` is either reverted (it was incidental) or, when the change truly needs it, added to
     the write set with `-AddWriteSet` (Auto-accept). Only a `WRITESET-OVERLAP` refusal marks the task `blocked`.
   - The last run before export must be `Invoke-Grader.ps1 -Label wt` on the final worktree content: the integrator
     reads that log (its clause results and `GRADER sha`) to tell a check defect from a code defect when main goes red.
   - Write the TEST RECORD to `.streams\verdicts\<task>.tests.md` and set `artifacts.testRecord`:
     - the clause-to-test map (A-id, test name and filter, the REQ/AC it proves);
     - the impact list (I-id, test, and the reason it was chosen: which changed file or caller it covers);
     - the RED output (the `red` and `red-check` logs, quoted per entry) and the GREEN output (the `wt` log), each with
       its `GRADER sha`.
7. **Verify.** Launch a fresh blind subagent, `foreman-verifier`, with `model: "sonnet"` on the Agent call (a subagent
   model named in your runner rules wins). Give it the requirement clauses, the ticket, the test record, the check,
   the author's grader when there is one, and the patch, and never the builder's reasoning. Give it also the list of
   auto-accepted decisions and widenings, as facts to grade against, not as reasoning. It re-runs `Invoke-Grader.ps1`
   in the worktree and is told to REFUTE:
   - an acceptance clause with no test, or a test that does not prove its clause;
   - a test a wrong change could pass;
   - an existing test that was weakened, skipped or deleted;
   - an impact list that misses an obvious caller or test of a changed file, or a fix task's sweep impact (step 4b);
   - a RED that did not fail for the clause's stated reason;
   - on speedmerchants, an ADDED comment line that breaks the repo's `AGENTS.md` comment rules (section "Comments and
     source-text tests" below): a new `///` on a private or internal member, history wording, a task or inbox id, a new
     `//` block of 6 or more lines, commented-out code, or a perishable stamp ("currently", "for now", "~20 min"). The
     verdict quotes the added line. Existing comments the patch does not touch are not findings;
   - on speedmerchants, a patch that changes what a web screen shows or does (`src/Web` pages, components, layout,
     navigation, routes) whose report has no `Screen check:` block for each affected screen. Before step 7, load the
     `speedy-screen-verify` skill, open each affected screen with `speedy-screen-drive` (or the battery fallback that
     skill names while the command is not built), look at the screenshots and write the block into your report. A
     screen listed under `saw` that the evidence files do not show is a FAIL.

   Its verdict goes to `.streams\verdicts\<task>.md`, auto-accepted decisions listed in it.
   - **Run the verifier in the FOREGROUND: an Agent call without `run_in_background`, and no Monitor, sleep loop or
     polling to wait for it.** The call returns with the verdict. Each wake-up of a background wait re-reads the whole
     context, and a Monitor that outlives the unit blocks the session's exit. If any background task, Monitor or shell
     is still running when the task's final state is recorded, stop it (TaskStop, or the PID's `Stop-Process`) before
     `unit_done`.
   - **Give the verifier its paths in forward-slash form, and tell it to quote every path in the Bash tool.** Its Bash
     tool is Git Bash, run in the repo root, where an unquoted backslash is an escape: the output then lands in the
     main tree under a mangled name. Put this line in the verifier prompt:
     "In Bash, write Windows paths with forward slashes (`D:/tmp/...`) and quote them; never redirect to a backslash path. Write scratch output only under `<scratchpad, forward slashes>`." <!-- example-path -->
   - **Bind the verifier to the builder's process rule (section Rules: stop only by recorded PID).** The verifier
     shares the host with every other unit, and a subagent does not inherit the unit's rules. Put this line in the
     verifier prompt:
     "Stop only processes you started, by the PID you recorded when you started them (`$p = Start-Process -PassThru` then `Stop-Process -Id $p.Id`, `taskkill /PID <pid> /T`). Never stop a process by name or command-line pattern: no `pkill`, `killall`, `pgrep | xargs kill`, `taskkill /IM` or `/FI`, `Stop-Process -Name`, and no `Get-Process`/`Get-CimInstance` filter piped into a stop. A run you cannot stop by its PID is left to finish and named in the verdict."
   - **THE BUILDER writes that file, not the verifier.** `foreman-verifier` holds Read, Glob, Grep and Bash only and
     its own contract forbids writes, so it returns the verdict text and the builder persists it verbatim. The file
     opens with one line saying the text below is the verifier's and that the builder only wrote it down. Never edit,
     shorten or answer that text: put the builder's own note under a separate heading if something needs saying. A
     read-only auditor is the point: an agent that can write into the tree it audits is a weaker auditor. A missing
     verdict file hands off a task whose verdict artifact does not exist.
   - **PASS**: go to step 8. Advisory findings are accepted or logged as follow-ups (Auto-accept), never a stop.
   - **FAIL**: one fix pass (steps 5 to 7). A second FAIL returns the task to `ticketed` (`-Cause verifier-fail`) with
     both verdicts in history. If the verdict says the ticket itself is wrong, the task returns to `planned` for
     re-authoring.
   - **A verifier that produces nothing is a stall, not a verdict.** A verifier that has run 30 minutes with zero
     output bytes, and left the worktree untouched over that time, is stopped and relaunched. Beat the claim while
     waiting. Before the relaunch, re-prove the worktree against the exported patch (byte-identical, CR stripped) so
     the new verifier grades the same content, and log one history line naming the stall, how long it ran and the
     HEAD. A relaunch is not a FAIL and does not count toward the two-verdict limit.
8. **Hand off.**
   `Update-Task.ps1 -Role build -To built -Release -Artifacts @{patch='.streams\patches\<t>.patch'; verdict='.streams\verdicts\<t>.md'; testRecord='.streams\verdicts\<t>.tests.md'}`
   sets the state, clears the claim, appends history and appends the ledger line to `.streams\owner\worktrees.md`
   itself (it prints `LEDGER <task> built`): never write that file yourself, because readers hash its earlier bytes.
   Go to step 2.
9. **Idle.** When nothing is claimable, end the cycle. A runner unit ends as its rules say (they forbid
   ScheduleWakeup). A `/loop` session calls ScheduleWakeup at about 1800 s (noop), because every wake re-reads the
   whole session context to find no work. A busy session still reads its inbox at the start of every cycle; only an
   idle session's inbox waits up to 30 minutes. When every group is `closed`, stop the loop.

## Claims and liveness

- Refresh `claim.beat` at each step boundary, and at least every 10 minutes during step 5. Add
  `-BeatSession <id> -BeatTask <t>` to every `Invoke-Grader.ps1` run: the grader beats the claim every 30 seconds
  while it runs. A bare `dotnet test` beats NOTHING, so a long test run outside the grader is how a claim goes stale
  mid-build: beat it with `Update-Task.ps1 -Beat` every few minutes, or run it through the grader. The watchdog exports
  and attaches a patch before it reaps, so a stale claim costs the build output rather than the work, but the claim
  still breaks.
- A claim whose `beat` is older than 45 minutes is stale: the watchdog breaks it and another builder can claim the
  task. The old worktree stays listed for the owner, and the new worktree is named `<task>-<n>`.
- A session that finds its claim taken over (`CLAIM-LOST`, exit 3 of `Update-Task.ps1`) stops that task. It leaves its
  worktree in place and claims another.
- **`DEP-MOVED` on your task** (a history line `DEP-MOVED <dep> built -> <state>`, written when a dependency your base
  stacked left `built`): your base holds a patch that may change. Finish the build as it stands. The integrator's
  `BASE-STALE` check bounces the task with the patch kept if the dependency lands different, and the next build
  restores your work on the true base. Do not widen onto that dependency's files, and say in the test record which
  dependency moved.

## Comments and source-text tests (speedmerchants AGENTS.md)

Every patch on speedmerchants follows these rules from the repo's `AGENTS.md`.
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

- Writes ONLY:
  - its own worktree;
  - `.streams\patches\`, `.streams\logs\`, `.streams\verdicts\`, `.streams\owner\worktrees.md` (only through
    `Update-Task.ps1 -To built`, step 8), and its own task's check `.streams\checks\<task>.ps1`;
  - the write-set paths of a task that delivers in place under `.streams` (`references\in-place-and-mockup.md`), and
    nothing else there;
  - `.streams\decisions.md`, only through `Update-Task.ps1 -AddWriteSet` (the script appends the line);
  - inbox lines, only through `Set-InboxItem.ps1` and `Send-InboxItem.ps1`;
  - the task fields `state / claim / artifacts / base / history`, and additions to its own `writeSet`, through the lock
    (the kit scripts take it).
- Never changes the main tree, the ticket, the grader or `dependsOn`, and never removes a path from a write set or
  adds one another open task owns. A wrong ticket or grader sends the task back to `planned` with the reason.
- Never prompts the owner. Every choice the builder can make is auto-accepted and logged (Auto-accept).
- **A multi-step probe with shell variables or `$(...)` runs as one script file.** Claude Code's own check prompts on
  a compound Bash command whose variables or command substitutions it cannot read ahead ("A variable in this command
  can't be checked before it runs", "This Bash command contains multiple operations"), and no allow rule was found
  that turns that check off. Write the steps to a file in the session scratchpad and run it as one call:
  `pwsh -NoProfile -File <scratchpad>\probe.ps1` or `bash <scratchpad>/probe.sh`. Container paths in docker arguments
  (`--entrypoint /bin/sh`, `-v <host>:/cmd.sh`, `docker cp <name>:/x`) do not trip the destructive-path guard.
- **Grade from the PowerShell tool, not the Bash tool.** Git Bash starts with SeBackupPrivilege and SeRestorePrivilege
  enabled, which bypass deny ACLs, so a deny-ACL test goes Inconclusive. `Invoke-Grader.ps1` turns both off on its own
  token at start; a test runner you start yourself from Git Bash keeps them.
- Never removes a worktree. Removal is the owner's call, from `.streams\owner\worktrees.md`.
- Never redirects a command's output into the repo. A log goes under `.streams\logs\` or into the session scratchpad.
  The watchdog prints a `JUNK` note for anything left in the repo root.
- Never commits, never branches, never stashes in the main tree.
- **Stops only processes it started, by the PID it recorded when it started them** (`$p = Start-Process -PassThru`,
  then `Stop-Process -Id $p.Id`; the PID a background command printed; `taskkill /PID <pid> /T`). Never by name or
  command-line pattern: no `pkill`, `killall`, `pgrep | xargs kill`, `taskkill /IM` or `/FI`, `Stop-Process -Name`,
  `Get-Process <name> | Stop-Process`, `wmic process where name=...`. The stream host is shared, so such a command
  kills every other builder's grader and the integrator's suite. A `-Live` unit's stream-unit mod REFUSES such a
  command outright instead of prompting. A hung child you did not record is not yours to stop: let the unit's limit
  end it, or name it in an inbox item.

## Scripts (in `${CLAUDE_SKILL_DIR}\..\stream-kit\scripts\`)

Run each as `pwsh -NoProfile -File <script> -Repo <repo> ...`. The steps above give the calls; this list adds the
results to act on.

- `Set-InboxItem.ps1 -Skill stream-build -Id <id> -By <session> -Status taken|done|declined|forwarded [-Note] [-ForwardTo]`:
  exit 8 = someone else has it, or you do not hold it.
- `Claim-Task.ps1 -Task <id>` claims one named task under the same gates; a refusal prints
  `REFUSED-TASK <id> : <gate>` with exit 2. The sort skips a task named by a live `taken` inbox item, since its grader
  may be under rewrite; the skip is a warning, and `-Task` overrides it.
- `Export-TaskPatch.ps1`: exit 2 lists `OUTSIDE` files (or prints `EMPTY`, or `IN-PLACE` for a task that delivers in
  place); widen with `Update-Task.ps1 -Role build -AddWriteSet <file[,file]> -Note "<why>"` (exit 7 =
  `WRITESET-OVERLAP`, nothing written), then export again. Exit 3 lists `COMPOSITION-EDIT <file> ...` lines: the task
  shares that composition or registration file (`src/Composition/`, `Program.cs`, `*Module.cs`,
  `*ServiceCollectionExtensions.cs`, `Routes.razor`) with another open task and no dependsOn order, so the integrator
  merges the two patches by their added lines and your change there may only APPEND lines. Keep the existing lines
  byte-identical and add yours, then export again; when the ticket truly needs an existing line changed or removed,
  move the task `-To blocked -Note "needs an order with <task> on <file>"` so the plan adds one.
- `Update-Task.ps1` at hand-off: a task handed off without `artifacts.check` cannot be re-verified on main except by an
  author grader; a task with neither is bounced by the integrator.
  - A task whose clauses are already true at HEAD (no code change) is a supported hand-off: name the test record (or
    any file with no `diff --git` section) as `patch`; the integrator runs the check or grader on main in place,
    integrates with no commit on green and sends it back to `ticketed` on red.
  - The failure moves use `-To ticketed`, `-To planned` or `-To blocked`, each with `-Note`. A move back to `ticketed`
    also names why with `-Cause`: `verifier-fail` after a verifier FAIL, `capacity-limit` when the unit ran out of
    time or context, `base-moved` when the base no longer holds, else `other` (the status page counts quality rejects by it).
    Exit 3 = `CLAIM-LOST`.
