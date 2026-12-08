---
name: feedback-no-iaas-changes-lab-only
description: "Gene 2026-12-06: make NO changes to the IaaS machines (SMVMTR1-3 CrewChief/TestAuto data, SMVM1-3, SMVMDB1-3) going forward; focus on the CorpProxMox01 lab only"
metadata:
  node_type: memory
  type: feedback
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-06T20:37:23.201Z
---

Gene 2026-12-06 15:36: "do not make changes to the IaaS machine going forward focus on the lab machine."

**Why:** I rolled the Matching TestAutoDatabaseServer key out to SMVMTR1-3 as part of "fix all boxes"; Gene wants the IaaS fleet left alone while the lab work goes on.
**How to apply:** "All boxes" for pack/lab work now = the three CorpProxMox01 lab harnesses (connect/crud/matching) and the lab pairs only. Do not edit, deploy to or run workloads against SMVMTR1-3 data folders, SMVM1-3 or SMVMDB1-3. Read-only lookups (git repo on SMVMTR1, PROD ScenarioMgt reads for comparisons) are still fine; repo commits on SMVMTR1 are code work, not IaaS changes. Supersedes the "all boxes" line in [[feedback-corpltr94-not-a-rollout-box]]. Related: [[project_lab_prometheus_and_three_pack_test_2026-12-03]]
