# Run records that did not end cleanly

Read this when a run record under `.streams\suites\runs\` ends other than `done` and attributed, or reads `done` with `screen` `pending`, or when a suite or retest log needs reading.

| Record shows | Cause | Do |
|---|---|---|
| `done`, `screen` `pending`, the run's process alive | the flaky screen is still running | wait; never run `Register-SuiteFailures.ps1` by hand then (it refuses: `SCREEN-PENDING`, exit 3) |
| `done`, `screen` `pending`, the run's process dead | pending holds only while the run's process lives | attribute by hand |
| `setup-failed` | a setup step failed | fix the environment or the run definition, then start a `-Reason manual` run |
| `lock-lost` | another session took your lock mid-run | re-enter and start a new run |
| `abandoned` | its process died (a reboot, a killed unit) | start a new run |
| an `attributionError` field | export, flaky screen or attribution threw; the close rule reads `NOT-ATTRIBUTED` | fix the cause and run `Register-SuiteFailures.ps1 -Run <run>` yourself |

What the legs script runs, for reading its logs:
- every command goes through `Invoke-IntegratorRun.ps1`, which beats your lock;
- the export is `Export-SuiteResults.ps1` (`runs\<run>.results.json`, from trx and Playwright json);
- the flaky screen is `Invoke-Retest.ps1 -Mode flaky`;
- attribution is `Register-SuiteFailures.ps1` (`runs\<run>.attribution.json`).

Tier 3 filters, for reading a retest log: per dotnet project `--filter "FullyQualifiedName~<Class.Method>"` (never `=`, which breaks on DataRow names); the failed Playwright files with an escaped `--grep` anchored at the title plus any `@tags`. The retest's new snapshot gets the run definition's `retestSetup` steps, or its `setup` steps when there are none (npm ci, the build).
