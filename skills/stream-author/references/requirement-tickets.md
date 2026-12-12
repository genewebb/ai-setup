# Ticket sections for requirement files and decisions

Read this in step 4 when the task's write set holds requirement files (`docs\requirements\...`), or the task may add a
local decision or an ADR. Add each section whose condition the task meets.

- **Review rounds**, only on a requirement review-fix task: a task whose write set holds requirement files and whose
  work reviews them until they pass. State the ANCHORED loop of stream-build (`references\requirement-tasks.md`, "Anchored review rounds") and never
  an unanchored "fresh clean-session review rounds until each passes": round 1 full, round N checks only the round N-1
  findings plus regressions in text changed since N-1, and one full fresh clean-session review with no open finding is
  the pass gate. Name the task log (`.streams\logs\<task>.md`) and the review-log path pattern; the ticket never asks
  for a process note (round counts, review ids, finding lists) in a requirement file.
- **Clause ids**, on every task whose write set holds requirement files: one acceptance clause requires the report and
  the `built` note to carry the line `AC-IDS added: <ids> renamed: <old> -> <new>` (stream-build "Clause ids in the
  report"), so the planner can name each new id on a task before the status tile reads `left to plan unknown`.
- **Decision basis**, on every task that may add a local decision or an ADR: a new `basis` cites the tracked copy
  under `docs/requirements/evidence/decision-basis/<folder>/<file>` (`<folder>` is `logs`, `tickets`, `verdicts` or
  `adhoc`), never a `.streams` log, ticket, verdict or adhoc file, and the copy lands in the same patch. Put
  `docs/requirements/evidence/decision-basis/**` in the write set and state this in an acceptance clause:
  `reqtools.py validate` reports an ERROR for a basis citation whose tracked copy is missing.
