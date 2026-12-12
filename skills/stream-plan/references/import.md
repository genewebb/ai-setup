# Import (`/stream-plan import <group> <ticket paths>`)

Each ticket must already name its write set, its REQ/AC ids, its targeted tests and its dependencies. A ticket missing
any of these is refused and listed.

Before release, run `Test-GraderPortability.ps1 -Grader <grader>` on every imported grader (for a shim, it also reads
the grader the shim calls). A grader that is not `PORTABLE` compares file times, reads MyLoop row state, or leaves
`-Since` unset, so it cannot pass after `git apply` on main, or it passes on stale evidence. Release that task with
`artifacts.grader` set to null, so it enters `planned` and an author makes the grader portable. Log the flags per task
in `decisions.md`. The ticket stays.

Release as **Rules** in the main file says. An imported task with a reviewed ticket and grader enters as `ticketed`.
