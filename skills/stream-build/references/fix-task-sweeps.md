# Sweep impact for a fix task

Read this when the task has `origin` integration (a fix task `<G>.R<n>F<k>`) and its write set touches
`src/Web/Documentation/**` or `tests/Tests.E2E/helpers/**`.

Such a task must also list, as `I` entries of its check (step 4b), the static sweeps that read those files:

- in `tests/Tests.Criteria`, the sweep and proof classes (`FullyQualifiedName~Sweep|FullyQualifiedName~E2EProof`);
- in `tests/Tests.Unit`, the doc, census, sweep and help-page classes
  (`FullyQualifiedName~Docs|FullyQualifiedName~Census|FullyQualifiedName~Sweep|FullyQualifiedName~HelpPage`).

Run them in the worktree before hand-off like any other `I` entry. These sweeps read the files as text, so a change
that compiles and passes its own clause tests can still break them.

When the run definition (`.streams\suites\<G>.run.json`) has `retestSweeps` with `whenPaths`, those globs and filters
replace the two literal paths and filters here.
