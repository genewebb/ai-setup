# Grader contract

Read this before you write or change a grader (step 5, or an inbox item that changes one). A grader goes to
`.streams\graders\<task>.ps1` under this contract:

- `param([string]$Root)`. It runs against any tree (the main tree or a worktree).
- It checks one clause per C-id: a targeted `dotnet test --filter`, a static pin (a regex over a file), or a captured
  output check.
- It prints one `PASS Cn` or `FAIL Cn: <reason>` line per clause and exits 0 only when every clause passes.
- It never runs a whole suite and never runs another task's grader. Suites belong to the integration task.
- It must survive the build-then-apply hand-off: the same content must grade the same in a worktree and on main
  after `git apply`. So it never compares file times, never reads MyLoop state (`.loop\rows`), and never reads a
  path outside the tree it is given. Evidence that must be fresh is compared with `$env:STREAM_SINCE_UTC`, which
  `Invoke-Grader.ps1` sets (the claim time; for an integration task, the group's latest integration).
- It pins CONTENT, never a commit id: a history re-import replaces commit ids, and every clause that reads a baseline
  with `git cat-file blob <sha>:<path>` then reports FAIL. Carry a baseline as a SHA-256 pin, or as a base64 blob
  checked against a SHA-256 after decoding, and ask git nothing. A grader that must resolve a commit fails loudly with
  the re-pin instruction rather than reporting a clause FAIL.
- It never delegates a clause to a script outside the tree: when that script goes, the clause prints nothing, the
  grader can never pass and its red says nothing about the code. The lint flags `COMMIT-PIN`, `OUTSIDE-TREE` and
  `DEAD-DELEGATE` for exactly these.
- It never asserts the ABSENCE of something in a file OUTSIDE its task's write set. A grader is re-run on main at
  group close-out, and by then a later task has legitimately edited that file, so the clause reports a defect the
  board itself planned. Scope lives in the ticket and in the write set, which `Export-TaskPatch.ps1` enforces. Pin
  what THIS task's files do, not what another task's file must not.
- A clause that reads a trx result by name trims it: MSTest writes a DataRow result as `MyTest ("arg")`, so
  `($r.Node.testName -split '\(')[0]` keeps a trailing space and a test that ran reads as "did not run". Use
  `((...)[0]).Trim()`, or map `testId` to the method name; the lint flags `UNTRIMMED-TESTNAME`. Each grader keeps its
  own reader: a shared helper outside the tree is the delegate the rule above forbids.
- `Test-GraderPortability.ps1 -Grader .streams\graders\<t>.ps1` must print `PORTABLE` (exit 0). A
  `# portable: CODE reason` line in the grader waives a flag you have checked is harmless.
