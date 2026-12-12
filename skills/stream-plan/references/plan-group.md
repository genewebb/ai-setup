# Plan a group (`/stream-plan` + start prompt)

Read this before planning a group from a start prompt, and for the record page on a revise.

## Start prompt (required)

A plan never starts from "all the requirements". The owner states the scope, and everything else is out of scope.

```
/stream-plan
repo:         {StreamRepo}
requirements: {StreamRepo}\docs\requirements\     (one or more folders or files)
groups:
  - G2 "Backup and Restore": FEAT-BACKUP-RESTORE-001
  - G3 "Steps": FEAT-STEPS-001 (REQ-STP-001..014 only)
exclude:      REQ-STP-015..020, anything marked DRAFT                 (optional)
```

- **repo**: the tree the tasks change. `.streams\` is created there.
- **requirements**: where the text lives. Only these paths are read as requirements.
- **groups**: one or more groups. Each gets an id, a name, and an explicit list of features, REQ ids, AC ids or sections.
  A group can hold part of a feature.
- **exclude**: optional carve-outs inside a named feature.

If a field is missing or ambiguous, the first AskUserQuestion round asks for it, and nothing is read until it is answered.
The resolved scope is written to `.streams\plans\<group>.scope.md` as the exact list of clause ids in scope, and it
heads the record page under **In scope** and **Out of scope (not planned)**.

## Steps for each group

1. **Scope.** Resolve the group's list into clause ids. Record each feature's requirement status (READY, REVIEW, DRAFT).
   Only READY text is planned. An in-scope clause that is not READY becomes a question, not a task.
2. **Read the requirements**: every in-scope REQ and AC clause, plus the live amendments that touch those clauses.
   Out-of-scope text is read only when an in-scope clause refers to it, and it is never planned.
3. **Gap matrix.** For each in-scope AC clause, record one of `built+tested` / `built-untested` / `partial` /
   `contradicts-text` / `missing`, each with `file:line` evidence. Read code only to answer a clause. Do not survey the
   codebase.
4. **Questions.** Some things go to the owner through AskUserQuestion, in rounds of at most 4: anything the text leaves
   open, anything it contradicts, anything the code contradicts, and any in-scope clause that needs out-of-scope work.
   Every question carries a recommended option, listed first. Answers are logged in `.streams\decisions.md` (why and how).
5. **Cut tasks**, as **Cut and order tasks** in the main file says.
6. **Order**, as the same section says. Show the lanes (tasks that can run at the same time) and the critical path.
7. **Record page.** Publish one artifact per group:
   - scope in and out;
   - the gap matrix;
   - the task table (id, title, why = REQ/AC ids, write set, depends on, estimate, targeted tests, gate);
   - lanes and critical path;
   - decisions taken.
8. **Release** in the same turn, with no approval wait. Write every task to `tasks.json` as `planned`, set the group
   to `released` with the page link in `planPage`, and log it (the release call is under **Rules** in the main file).
   End the turn with the page link and the release report. Changes the owner wants later come through `revise`.
   The release report lists every inbox item still open.
