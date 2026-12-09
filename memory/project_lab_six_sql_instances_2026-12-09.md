---
name: project-lab-six-sql-instances-2026-12-09
description: Gene 2026-12-09 decided the CorpProxMox01 lab uses 6 SQL instances - Profisee DB and ModelSource DB never in the same instance; plan docs/lab/2026-12-09-six-sql-instances-plan.md
metadata:
  node_type: memory
  type: project
  originSessionId: 4946bac9-ff53-4537-a126-6d8d175f067f
  modified: 2026-12-09T16:34:40.823Z
---

Gene decided on 2026-12-09 (11:33 EST) that the lab has six Linux SQL instances: Profisee DB for Connect, CRUD and Matching, plus ModelSourceConnect, ModelSourceCRUD and ModelSourceMatching, each in its own instance. Quotes: "we need to keep those separate", "we dont want to mix profisee dbs with the model source", two SQL connections instead of one is acceptable overhead.

**Why:** a ModelSource DB is a stable, saved source, and it must not share an instance with the Profisee DB under test.

**How to apply:**
- Packs need a `<family>/machines:ModelSourceServerName` key. For IaaS boxes it holds the same value as DatabaseServerName, so they are unchanged.
- Source restores, service configuration DbServer and the TestAuto SourceRecordDB connection point at that key.
- Cross-DB checks (matching_parts source(), gen_matching_large, gen_crud PDATA count) must work over two connections.
- Plan with open questions: speed-merchants `docs/lab/2026-12-09-six-sql-instances-plan.md`.
- No testing until the setup is done.
- Related: [[project-lab-multi-release-25r4-plan-2026-12-06]].

**Status 2026-12-09 12:25 EST:**
- All 4 generators are changed, regenerated and their tests are green. The changes are uncommitted.
- ModelSource VMs 9415/9425/9435 (172.16.10.215/.225/.235) are running.
- ModelSourceMatching was copied to 9435 and verified identical. It already holds the 1M and 10M tables; 500M is needed only for 100M.
- PDATA 1K/1M backups were copied to 9415/9425, and ConnectExport to 9415.
- Matching harness 9433: the pack is restored and ModelSourceServerName = 172.16.10.235.
- Blocker: the TestAuto SourceRecordDB secret (encrypted TestAutoSecrets profile, master password) on the matching and CRUD harnesses must name the source VM. Only Gene can edit it.
- Lab SQL helper: pass SQL to `docker exec -i` through stdin, into a unique file. Never use a fixed /tmp name: on 12/09 a stale /tmp/q.sql from another account ran instead.

**Decisions 2026-12-09 13:00-13:40 EST (Gene, AskUserQuestion):**
- Each pack has ONE ModelSource* DB in ONE Linux container. It holds the tables for every size of that pack, is set up once, and is read-only afterwards ("unless we make changes").
- Connect and CRUD change to per-size tables (PDATA1K, PDATA10K, PDATA100K, PDATA1M) loaded once. Runs read PDATA<Size> and never restore the source DB. ConnectExport stays writable beside ModelSourceConnect.
- Connect sizes add 10K and 100K. Matching sizes add 10M (done in git).
- 100M matching: one shared RetailClient100MScenario1. matching (slice 10M) keeps the standard Scenario2/3b/3c names; matching-large (slice 1M) reads RetailClient100MSlice1MScenario2/3b/3c.
- TestAuto takes a SourceRecord override {Server, Database}; the login comes from the harness secret (TestAuto 16.1.1 lab build). This replaces the blocker above.

**Status 2026-12-09 14:35 EST:**
- Matching 1K is GREEN on the 6-instance layout (13:30-14:29). The source reads were proven to hit 9435 (index usage stats), and the old ModelSourceMatching on 9431 is OFFLINE.
- ModelSourceMatching on 9435 holds every size: 1K-10M plus `RetailClient100MScenario1/2/3b/3c` and `RetailClient100MSlice1MScenario2/3b/3c`.
- Lesson: a sqlcmd file run without `-d` lands in the login's default DB (`master`). Build-MatchingScenarioTables `-SqlOut` now writes `USE [db]` first.
- Connect/CRUD per-size PDATA refactor is being done by an agent (generator code only).

**Decision 2026-12-09 15:10 EST (Gene):** ConnectExport moves to its own SQL VM (VM 9416, 172.16.10.216, 8 vCPU / 32 GB, node 1, pins 24-25,46-47,120-121,142-143, Disk8). After that ModelSourceConnect's VM holds only ModelSourceConnect, read-only. That makes 7 lab SQL instances. The move happens after the running connect 1K test. Connect pack gains ConnectExportServerName(+FQDN) and ExportMasterConnectionString.
- Gene 2026-12-09 15:15: checked the lab SQL containers in SSMS; the layout is correct apart from the ConnectExport move.

**Status 2026-12-09 15:35 EST:**
- crud-test 1K GREEN on the new layout (14:47-15:27, source 9425 PDATA1K).
- Backup `/mnt/disk9/DBBackups/CRUD/ModelSourceCRUD-20261209.bak`, SHA-256 `efa75115863375379739a705334298554eb6e6f0b729133b5adcfa68e6e7dcc6`, equal on both copies (VM copy in /sqldata/data on 9425).
- connect-test-sql-server-export 1K FAILED 15:02: the restored Connect baseline holds the service configuration 'SQL Server Model Source' on the old server 172.16.10.211 (ModelSourceConnect offline there). connect-base-create skips when a baseline exists. Fix = move the old baseline aside and rerun connect-base-create after the ConnectExport VM move. The agent is adding a preflight check for stale service-configuration servers.
- Old copies dropped (ONLINE, then DROP, so SQL deleted the files) on every release SQL container: 9421 and 9431 on 25r4/26r1/26r2/26r3/26r4t; 9411 on 25r4/26r1/26r3/26r4t. Only 9411 26r2 ModelSourceConnect + ConnectExport (offline) remain, kept until connect is green.
- Lab gotcha: `profisee-sql-sql-1` (mounts all of /sqldata and /sqllog) IS the 26R3 release SQL container, not a leftover. Release containers are `profisee-sql-<rel>-sql-1` with /sqldata/releases/<rel>. Only one SQL container runs per VM, because they share the port.
- Script `/tmp/relclean2.sh <vm> <rel> [container]` on the host: stops 26r2, starts the release SQL, drops ModelSource*/ConnectExport, then restores 26r2.

**Update 2026-12-09 16:10 EST (replaces the 15:10 pins):**
- 9416 runs on node 0: pins 16-19,112-115, 8 vCPU / 32 GB. Gene approved this after I found that my 24-25/120-121 pick used `lab/host:HousekeepingCpus` (0-1, 24-25, 48-49, 72-73 + SMT siblings: never pin those).
- New template 9331 (`tai-cpm01-lab2-psqlsrc-small`, Disk9) = full clone of 9330 with blank 128/64 GB SQL disks. A full clone keeps the source disk sizes, and Disk8 is thick LVM, so a 9330 clone (704 GB) would not fit. connect.ExpSourceVmId = 9331.
- ModelSourceMatching set READ_ONLY (no matching step writes to the source).
- Connect harness 9413 keys: ConnectExportServerName 172.16.10.216, FQDN `172.16.10.216,1433`, ExportMasterConnectionString = source string with the IP changed. The pre-change files are kept as `*.before-export-20261209-155940`.
- Old baseline renamed on 9411: `/sqldata/releases/26r2/data/profisee_ConnectBaseline_PDATA_26R2.bak.before-server-split-20261209`.
- Service configuration JSON path verified: `connex.tServiceConfiguration.[Configuration]` `$.Settings.ServerName.Value` (e.g. `172.16.10.211,1433`).

**DONE 2026-12-09 16:40 EST: all lab SQL setup is complete.** Connect, CRUD and Matching 1K are GREEN on the 7-instance layout.
- Each side VM holds only its own database: 9415 ModelSourceConnect (READ_ONLY), 9425 ModelSourceCRUD (READ_ONLY), 9435 ModelSourceMatching (READ_ONLY), 9416 ConnectExport.
- Disk9 backups (SHA-256 equal on both copies):
  - Connect: `1b5bd2af8a932b65e605e8c25aad42270c7981079f7ecd70a89b10ea7490d97b`
  - CRUD: `efa75115...`
  - Matching: `01003236...`
- Docs updated: plan doc topology plus evening record; help pages 81_PackLab (Lab topology section, the lab-source/lab-export build rows, the source-VM disk rule) and 62 (lab note); lab CLAUDE.md topology and pin rules.
- Nothing is committed (Gene commits). bb334352 holds the earlier version of the service-configuration check; the working tree holds the safe version.
- Optional left over: old seed and move .bak files on the Profisee VMs; the 129 GB 500M .bak on 9435; host forwards to the side VMs (not asked for).
