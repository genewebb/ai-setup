---
name: project-smvm2-matching-1m-26r4t-2026-12-01
description: "12/01 Matching 1M on SMVM2/SMVMTR2/SMVMDB2: box serves Profisee 26.4.0.452 but pack ref data says 26R3T/26.3.0; run version passed as --param 26R4T/26.4.0; CrewChief there = 10.0.12"
metadata:
  node_type: memory
  type: project
  originSessionId: 2e815177-47c6-413b-adf4-aec059593d61
  modified: 2026-12-01T22:52:13.535Z
---

12/01/2026 Matching 1M prep + run on SMVM2 (app) / SMVMTR2 (CrewChief, TestAuto) / SMVMDB2 (SQL).

Facts found:
- SMVM2 IIS serves Profisee 26.4.0.452 (installed 11/11); 26.3.0 folder has no Configuration exe. Every pack's
  reference data on SMVMTR2 still says ProfiseeVersionCode 26R3T / 26.3.0. Gene's 11/13 CRUD runs there passed
  26R4T / 26.4.0 as params (restores profisee_CRUD_run-start_26R4T.bak). So version goes as `--param`, ref data untouched.
- CrewChief on SMVMTR2 = 10.0.12 (installed 11/12, commit d436542e), though Gene said latest was installed; repo is 15.0.0.
  Matching pack on the box is byte-identical to repo; common pack workloads differ (repo newer). Classic Configuration
  on 26.4.0 works with it (base-create 12/01, CRUD 11/13).
- SMVMDB2: backups E:\SQLBackups, ModelSourceMatching has 1K-1M (+10M) scenario tables. WinRM to SMVMDB2 fails
  (Kerberos); SQL works from laptop via ODBC with ServerSPN=MSSQLSvc/SMVMDB2.corp.profisee.com.

Run 12/01 (CLI runner queue on SMVMTR2): matching-base-create (made profisee_Matching_empty_26R4T.bak, 9 min),
matching-setup, matching-preflight all green; matching-test Size=1M started 22:51 UTC.

**How to apply:** next SMVM2 Matching run passes ProfiseeVersionCode=26R4T ProfiseeVersionNumber=26.4.0 (or Gene updates
ref data). Related: [[reference_crewchief_cli_runner_smvmtr1]] [[project_multi_version_lanes_2026-11-09]]
