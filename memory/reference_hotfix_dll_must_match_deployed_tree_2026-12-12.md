---
name: reference-hotfix-dll-must-match-deployed-tree-2026-12-12
description: A lab hot-fix DLL rebuilt from the commit in ProductVersion lost uncommitted code the deployed build had (SourceRecord override); 10M 3b batches then hit the wrong SQL server
metadata:
  node_type: memory
  type: reference
  originSessionId: 23afe883-30de-48c6-a04d-eceab360866e
  modified: 2026-12-12T15:22:47.867Z
---

On 12/12 the lab TestAuto hot-fix `TestAuto.Scenarios.dll` (update-job dedupe, hash CEBA1353...) was rebuilt from clean commit
2afda518, because the deployed DLLs carry `ProductVersion 1.0.0+2afda518`. But the deployed 12/09 13:14 build came from a
**dirty tree** at 2afda518: it already held the SourceRecord Server/Database override in
`TestAuto.Scenarios/Helpers/DatabaseConnectionStringHelper.cs`, which was committed later as bb334352 (12/09 15:26).

Result: after the 09:58 deploy, every UnifiedMatchingScenario batch job ignored the scenario's
`SubjectAreaOverrides.SourceRecord {Server 172.16.10.235, Database ModelSourceMatching}`. The jobs fell back to the harness
secret `SourceRecordDB` (the Profisee SQL instance 9431, where ModelSourceMatching is OFFLINE on purpose), so they failed with
"Cannot open database "ModelSourceMatching" ... Login failed for user 'profisee'" (26R4P Matching 10M Scenario 3b, tries 1 and 2).

Fix: build 657877EA... = 2afda518 + bb334352 helper + the two update-job files (tree: scratchpad `src-2afda518`). It is staged
as `C:\LabInstall\staged\TestAuto.Scenarios.dll.657` on 9433, 9423 and 9413. Applied through `predeploy\matching.ps1`; the crud
and connect `.hold` hooks point at it too.

**How to apply:** before rebuilding a deployed DLL, diff the commit in ProductVersion against later commits for files in that
project (`git diff --stat <ver> <next> -- <project>`), and include work committed soon after the build time. A version stamp
names the HEAD commit, not the tree. After any lab TestAuto hot-fix, check the first batch of the next run for SQL login
failures in the 9431 errorlog. See [[reference_multiserver_update_job_pileup_2026-12-12]].
