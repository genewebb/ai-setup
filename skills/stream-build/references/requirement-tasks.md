# Tasks that edit requirement files or add a decision

Read this when the patch edits requirement files (`docs\requirements\...`), when the task is a requirement review-fix
task, or when the patch adds a local decision or an ADR.

- Sections "Clause ids in the report" and "Decision basis" apply to ANY such task, a review-fix task or not.
- Section "Anchored review rounds" applies to a requirement review-fix task only.

## Clause ids in the report

Any task whose patch edits requirement files ends its report (`.streams\logs\<task>.md`) and its `built` note with one
line `AC-IDS added: <ids> renamed: <old> -> <new>, ...` (`none` for an empty part), listing every acceptance clause id
the change added or renumbered. The planner names those ids on a build or audit task at close; an id no task names
makes the status tile read `left to plan unknown` once its group is closed.

## Decision basis

Any task whose patch adds a local decision or an ADR: a new `basis` cites the tracked copy
`docs/requirements/evidence/decision-basis/<folder>/<file>` (`<folder>` is `logs`, `tickets`, `verdicts` or `adhoc`),
never a `.streams` log, ticket, verdict or adhoc file. Copy the cited file from the main tree's `.streams` into that
path in the same patch. Run the secret census (`scripts/Assert-NoTrackedSecrets.ps1`) over the copies and put a
summary file at the path of any file it flags. `reqtools.py validate` reports an ERROR for a basis whose copy is
missing. A copy path outside the write set is a widening (`Update-Task.ps1 -AddWriteSet`).

## Anchored review rounds

A requirement review-fix task edits requirement files and reviews each one until it passes. A full fresh review every
round does not converge, because each fresh reviewer re-reads the whole file and finds new things. So the review loop
is ANCHORED, whatever an older ticket or note on the task says ("clean-session review rounds until each passes" means
this loop):

1. **Round 1 is a full review**: a fresh subagent given the repo's review prompt and the file and nothing else (the
   clean-session rule of `docs\requirements\RequirementDesign.md`, "Approval sequence"). Save its findings, numbered,
   in the review log.
2. **Fix** the findings in the file. An owner-only point with a safe default takes the recommended reading and is
   logged as one line in `.streams\decisions.md`
   (`- <yyyy-MM-ddTHH:mm:ssZ> [<session>] applied default: <task> | question | default applied | why`), never in the
   owner queue. One with no safe default is an `ESCALATE <task> | question | why no default` line in
   `.streams\owner\questions.md`.
3. **Round N (N > 1) is anchored**: a fresh subagent given the file, the round N-1 findings list, and the diff of the
   file since the revision round N-1 reviewed (`reqtools` revision ids in the log). It answers two questions only:
   is each N-1 finding closed (CLOSED / OPEN, with the quote), and does the changed text introduce a defect
   (REGRESSION, quoting changed lines only). It never reviews unchanged text. Its OPEN and REGRESSION items are the
   round's findings; fix them and run round N+1.
4. **The pass gate**: when an anchored round has no OPEN and no REGRESSION item, run ONE full fresh clean-session
   review, exactly as round 1 (the P-06 bar and every gate unchanged). No finding: the file passes, and this review
   is the review record the file carries. Any finding: those findings anchor the next rounds (step 3), and a later
   clean anchored round earns one more gate review.
5. **Where things go**: round logs, finding lists, CLOSED/OPEN tables and round counts go in the task log
   (`.streams\logs\<task>.md`) and its review logs, never in the requirement file. Only the gate review's record (a
   clean session, the review prompt only) is written into the file's review history; anchored rounds are working
   checks, not independent reviews.
6. A ticket's convergence stop ("if a round finds 20+ NEW findings, stop and report") counts only full reviews (round
   1 and gate reviews); an anchored round's count is the OPEN plus REGRESSION items.
