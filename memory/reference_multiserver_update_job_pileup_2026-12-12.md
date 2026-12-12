---
name: reference_multiserver_update_job_pileup_2026-12-12
description: Multi-server TestAuto runs queue one WorkloadExecutionUpdateJob per server; at 10M each re-reads 1M metric rows (~100 min) on 2 workload workers and starves the end-marker summary for hours
metadata:
  node_type: memory
  type: reference
  originSessionId: 23afe883-30de-48c6-a04d-eceab360866e
  modified: 2026-12-12T10:16:32.910Z
---

Seen 2026-12-12 on lab matching harness 9433 (26R4P Matching 10M Scenario 3a, 20 simulated users/servers).

- Each server of a multi-server run schedules its own `WorkloadExecutionUpdateJob` (queue `workload`, 2 workers on the harness).
- For a metrics scenario, each job re-reads ALL metric rows of the run: 1M rows at about 6 s per 1,000-row page = about 100 min per job.
- 20 such jobs queued ahead of the end-marker summary (MultiStepUtilityScenario, different WE code), so the CrewChief step waited about 10-15 h after the run ended.
- Read the queue with SqlClient on the harness: `testautojobs.JobQueue` join `testautojobs.Job`; `Arguments` JSON element 1 = the WE code; `FetchedAt` null = still queued.
- Fix committed 12/12 on speed-merchants `bug/testing_20261211/genewebb` (not pushed): a metrics update job returns early when a later same-code update job is still queued; the metric read stops at the counted total (an exact multiple of the page size used to ask for one page too many, which returned 400).
- A 1K run cannot prove the supersede path: jobs finish in about 1 s, so no siblings pile up. Prove it on a 10M run by looking for the "superseded" log line.
- Deleting queued Hangfire jobs through the API is refused by the auto-mode check. Ask Gene first. Gene approved it on 12/12. At 14:36 UTC, 11 queued duplicates were deleted on 9433 (19554-19604).
- Working delete recipe: the guest-exec wrapper runs Windows PowerShell 5.1, so write an inner script and run it with `C:\Program Files\PowerShell\7\pwsh.exe -File`.
  - In the inner script, add an `AssemblyLoadContext.Default` Resolving handler that probes `C:\Deploy\TestAuto\web`. Then load Hangfire.Core and Hangfire.SqlServer with `LoadFromAssemblyPath`.
  - Use `SqlServerStorage` (SchemaName testautojobs, PrepareSchemaIfNecessary false) and `GetMonitoringApi().EnqueuedJobs('workload', from, 500)` to pick the targets.
  - Delete with `[Hangfire.BackgroundJobClientExtensions]::Delete(client, id, 'Enqueued')`. It is an extension method, so PowerShell cannot call it on the instance.
  - Dead ends: running it in 5.1 (type-load errors), and the dashboard POST `/hangfire/jobs/enqueued/delete` (403: the antiforgery token is not rendered).
- Still open after the fix: the last job still does one full read (about 100 min). The page-read cost is the real fix target.

Related: [[project_new_hardware_test_campaign_2026-12-09]] [[feedback_no_stale_waits_check_liveness_2026-12-06]]
