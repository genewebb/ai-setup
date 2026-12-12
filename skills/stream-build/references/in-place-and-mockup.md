# In-place tasks and mockup tasks

Read this when the task's kind is `mockup`, or its write set lies ENTIRELY under `.streams\`.

## Tasks that deliver in place under `.streams`

A task whose write set lies ENTIRELY under `.streams\` has NO patch, because `.streams/` is in `.git/info/exclude`:
git never reports those files, so a worktree base cannot carry them, `git diff` cannot see them and
`Export-TaskPatch.ps1` refuses with `IN-PLACE <task> ...` rather than `EMPTY`. Two kinds of task are shaped this way:
a grader repair (`.streams\graders\<task>.ps1`) and an AC-coverage audit (`.streams\plans\<group>.ac-audit.md`).

Build one like a mockup task, not like a code task:

- Do NOT create a worktree. Write the artifact in the main tree, where its grader reads it.
- Run the task's grader (`Invoke-Grader.ps1 -Root <repo>`), and the blind verifier against the ticket's checks.
- On PASS move the task to `built` with the ARTIFACT's own path in `artifacts.patch`
  (for example `.streams\graders\G1.T02.ps1`).
- The integrator lands it with no tree change and no commit: `INTEGRATED <task> (in place)`.

This is the one case where a builder writes under `.streams\graders\` or `.streams\plans\`, and only for the
paths its own write set names.

## Mockup tasks

A `mockup` task delivered in place under `.streams\` has no patch; the integrator lands it with no tree change:
`INTEGRATED <task> (mockup)`. A `mockup` task whose write set is in the tree hands off a patch and lands like a docs
task (steps 3 to 8 of the main file).

Produce the screens with ui-ux-pro-max in the repo's standing layout, write them to
`<repo>\Documentation\mockups\<task>\` (HTML, CSS and SVG are committed; PNGs and other binaries are gitignored
there), publish or refresh the gallery artifact, and run the blind verifier against the ticket's checks. On PASS a
task with no patch goes to `built` with the gallery link in `artifacts.patch`. The owner's look is the separate `gate`
task that follows it.
