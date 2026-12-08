---
name: project-lab-multi-release-25r4-plan
description: "Gene 12/06: run the three lab test sets (connect sql-server, crud-test, matching-test) on 25R4, 26R1, 26R2 too; build 25R4 first, upgrade forward; CLU only if no other way; then 1M/10M. Plan draft speed-merchants docs/lab/2026-12-06-multi-release-plan.md (408f1cfb)"
metadata:
  node_type: memory
  type: project
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-06T21:06:05.915Z
---

Gene 2026-12-06 15:54: "We need all those tests as well for 25R4 26R1 26R2 ... We want the same saved VMs and Containers so we can run these 3 sets of tests against any release from 25R4 ... When we get them all working we will then do the full 1M and 10M tests ... If we get 25R4 setup for all runs then we can use those databases and do upgrades going forward." Avoid the Profisee CLU unless there is no other way. Gene may build parts by hand or instruct.

Facts 12/06: profiseeplatform has 25R4 and 26R1 as win22 only, 26R2 as win22 + win25. Lab app VMs are WS2025 with win25 in process isolation; Hyper-V isolation for win22 is unproven (lab/CLAUDE.md). Configuration only upgrades, so 25R4 must be built from empty or from a seed at 25R4 or older; the Profisee version behind each existing seed is unknown. There is no platform source checkout on SMVMTR1, so API gaps have to be found by probing. Host Disk1-7 have about 3 TB free each, and Disk8 is empty.

Plan phases: 0 = win22 runtime gate on the connect pair (lab-release-fresh, an empty SQL project); 1 = connect 25R4; 2 = matching; 3 = crud (the 10M TDATA rebuild is likely the biggest job); 4 = save; 5 = upgrade chain 26R1, 26R2; 6 = lineage decision, switch matrix, docs; 7 = 1M/10M.

Gene decisions 12/06 16:10:
- A WS2022 app VM per pair for 25R4 and 26R1 (process isolation; no Hyper-V attempt).
- Newest build tags pinned by digest: 2025r4.0-167333-win22, 2026r1.0-165860-win22, 2026r2.0-167151-win25.
- Standing rule: always use the latest OS and Linux SQL container when available, so 26R2 runs win25.
- Seeds: probe them.
- The host has no WS2022 ISO; it holds only the WS2025 eval ISO and virtio-win.

Seed probe 12/06: restored into a scratch SeedProbe DB, read meta.tSystem.ProductVersion, then dropped.
- profisee_Matching_empty.bak and profisee_connect_base.bak (both from SMVMDB1) are 26.3.0.1, schema 328.
- CRUD seed was not restored: 80 GB of files against 125 GB free. Logical names say it was created on 25R1, but it was backed up 11/10 from SMVMDB2 (26R3), so it is 26R3-level (inference).
- So every 25R4 model has to be built from empty. The version lives in meta.tSystem (ProductVersion, SchemaVersion).
- Crud SQL /sqldata is 76% full (512 GB; each base or run-start backup is about 49 GB), so the disk must grow before more releases.

**Why:** a release-over-release performance history on one lab.
**How to apply:** use lab-only changes ([[feedback-no-iaas-changes-lab-only]]); every release stays parked ([[feedback_lab_version_switch_save_first]]). Open decisions are listed at the end of the plan file. Related: [[project_lab_prometheus_and_three_pack_test_2026-12-03]]

## Progress 2026-12-06 evening
- WS2022 clone source VM 9321 finished (20348.5870, IIS+ARR+rewrite, pwsh 7.6.10, Docker CE 29.9.3, HTTPS front), stopped.
- connect twin `connect22` (VM 9414, shares .212 with 9412) builds; pack fixes 12cdc2ae (trust host key via guest agent),
  98bc57e3 (make file repo folders), 732debf0/7302ed4e (fresh-release drop step).
- **25R4 BLOCKED on license**: 11/20 file fails 'UtilityEntities', 3/19 file fails 'MCP' (MaestroFeatureType enum).
  Gene requested a 25R4-readable license (21:46). Needs a per-set license key in the pack when it arrives.
  SQL release 25r4 kept parked on the connect SQL VM (no Profisee DB).
- Gene 21:49: 26R1 next (expects current license works); if 26R1 fails the same way try 26R2, then STOP.
- 26r1 SQL release made from 25r4 (21:56); 9414 rebuilt with set connect22-26r1 (8fb0486a).
- Re-Configure in the same container fails (4060/18456); repeat first-time path = rm container + drop DB + drop login.
- 12/07: 26R1 connect22 + matching22 built/gated. Admin group: 26R1 no v1/Accounts -> Gene "skip per release": set
  adminGroupApi false; common-admin-group-set runWhen {{AdminGroupName}}; lab harness release step writes harness
  <family>/environment:AdminGroupName (lab group or blank+flag) (9c7baca1). Twin fixes: harness known-hosts trust,
  <pair>-harness machines rows, pair Family. Twins crud22=9424, matching22=9434.
- CRUD base (Gene 12/07): model import over REST only if release supports it (26R1 swagger: yes, Entities/Attributes
  POST/PUT), else UI/CLU export-import. TDATA via staging load.
- 25r4 SQL release still holds a configured Profisee DB + login from the last attempt: drop both before 25R4 rebuild.
- DECIDED Gene 2026-12-07 09:24 ("Agreed on your plan"): normal pack flow wherever the release supports it; backups
  only as gap fillers. Connect = normal (from empty over REST) on 26R1+. CRUD below 26R3 = Gene's batch CRUD backups
  (shared drive DBBackups\BatchCrudTests, 25R1..26R3, copied to D:\LabSeeds\crud). Matching below the first release with
  a MatchingStrategies REST API = Gene's 25R4 ReadyToLoad backup (upgrades). Release capabilities = saved-set flags
  (adminGroupApi, strategyEnableApi, startPoint); probe each release's swagger. Order: 26R1, 26R2, then 25R4 (license).
  Save a start point after each green pack. Gene: I may pull any backup needed to get the harness working.
- 26R1 progress 12/07: connect-base-create, preflight, sql-server export 1K GREEN (09:23); matching22 attach of the
  25R4 backup Succeeded 09:22.
- 26R1 GREEN on all three 12/07: crud-test 1K 11:52, matching-test 1K 13:43 (TestAuto 16.0.16 strategy-status fallback;
  orphaned Hangfire job removed first). Connect export+import 09:23/09:29.
- 26R2 started 12/07 13:54: new workload lab-release-sql-switch (twin <-> base app VM shares one SQL VM; switch the SQL
  release with both app VMs stopped), commit db8634db. Sets connect/crud/matching-26r2 pin 2026r2.0-167151-win25 by
  digest (plain 2026r2.0-win25 is a DIFFERENT later master "container refresh" build, not an alias). connect-26r2 =
  canary with adminGroupApi/strategyEnableApi false until the 26R2 swagger is read; fix crud/matching flags from it.
  Sequence per pair: lab-app-vm-stop <pair>22, lab-release-sql-switch From=<twin rel> To=26r4t, lab-app-vm-start <pair>,
  lab-release-fresh From=26r4t Release=26r2, then lab-app-attach (crud, matching). 26R1 configured DBs saved by
  lab-save-backup to D:\LabSeeds\crud22 / matching22 (profisee_<pack>_lab_26R1_ready.bak) before leaving the twins.
  TestAuto 16.0.16 on all three lab harnesses.
- 25R4 LICENSE SOLVED 12/07 14:45: Gene's new C:\Deploy\License\corpproxmox01_25R4.plic (written 14:03, differs from
  11/20 + 3/19 files) loads on 25R4 (lab-release-fresh crud22 26r1->25r4 green, no license errors). 25R4 runs on the
  twins crud22 (attach crud-batch-25r4) and matching22 (attach matching-ready-25r4); connect22 later (connect on 26R2).
- Lab gotchas 12/07: crud-test grows the Profisee log to ~79 GB -> sql-fresh copy fails on the 128 GB log disk (shrink
  From's log first). SQL Server can ignore SIGTERM; docker stop then left a stale "running" state + bound 1433 (fixed in
  the copy step). crewchief resume of a failed RunWorkloadStep reruns the child from entry 0.
- Stewardship (Gene asked 12/07): all CRUD stewardship specs target TDATA; Check Base State gates every run at TDATA
  >= 10M rows (26R3 10,002,325; 26R4T 10,002,374; 26R1 10,000,000).
- 25R4 per-release differences found 12/07 (all now release values, lab set fields -> harness <family>/environment):
  Connect import artifactVersion 1.5.1.0 (ConnectArtifactVersion; 26R1+ 1.7.1.0); Connect strategy list has no
  serviceConfigurationName (cleanup uses the 403 CNX00050 strategy names); PATCH v1/Matching/{s} enables only with
  continuousMatchingSetting (MatchingEnableField; 26R1+ status); Matching service: no IdleStatus AND strategies/{name}
  422 -> TestAuto 16.0.17 reads REST GET v1/Matching processingStatus (98 FINISHED). Harness release step script must stay
  under the 8191-char command line (one key table now, test guards it).
- 25R4 GREEN: Connect 16:32, CRUD 17:53 (12/07). Matching 25R4 rerun with 16.0.17 started 18:2x. Crud pair moving to 26R2.

**1K table COMPLETE 2026-12-07 21:50:** connect, crud-test and matching-test passed at 1K on 25R4, 26R1, 26R2, 26R3 and 26R4T (plan doc commit 527f417f). 26R2 matching proof: 1 399 of 1 427 RetailClient records clustered. Off-box backups in D:\LabSeeds\<pack> on SMVMTR1 cover only 26R3 (all), 26R2 crud+matching, 25R4 matching; 9 cells missing at 21:56, Gene chose saves FIRST, then docs (12/07 21:58). Tonight's 3 saves were taken right after a test, not after lab-reset. Next phase per Gene: 1M/10M later; first the queued Speedy pack-run wizard work, see [[project-speedy-pack-run-wizard-2026-12-07]].

**12/08 00:46: all 9 saves for the next run DONE** (E:\LabSeeds\<pair>, hashes in E:\LabSeeds\SHA256SUMS-saves-20261207.txt and the plan doc, speed-merchants 13b4bc97). Pairs end on 26R2. CrewChief 527f417f on all 3 harnesses 00:49. Base copy to E:\LabSeeds\bases running (MANIFEST.txt), then labupdate (OS updates incl. twins). Open: matching 26R4T save is 24 MB vs ~500 MB for 26R1/26R2, not verified by restore.
**12/08 08:03: lab rule round complete** - base copy 88 files to E:\LabSeeds\bases (0 fails), OS updates on all SQL VMs, harnesses, app VMs and twins (twins via SQL switch to 25r4), CrewChief 527f417f on harnesses; pairs on 26R2 healthy (plan doc 2nd commit after 13b4bc97). Open: 43 idle tester ssh sessions on connect SQL VM; matching 26R4T save size check.
