---
name: feedback-lab-installs-and-deletes-preapproved
description: "Gene 2026-12-06 20:00: standing OK to run any install command needed for the lab multi-release goal, and to delete images or other items the goal needs, without asking each time"
metadata:
  node_type: memory
  type: feedback
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-07T01:08:46.968Z
---

Gene 2026-12-06 ~20:00: "You have permission to run the install command you need to complete your goal without asking each time" and "This includes deleting the images or other items you need".

**Why:** asking per install or per cleanup stalls the unattended multi-release build (25R4/26R1/26R2 on the CorpProxMox01 lab).
**How to apply:** on the lab (CorpProxMox01 host, lab pairs, lab harnesses, lab source VMs, lab runner data folder) run installs and delete container images, old containers, temp files, stale VMs or folders that the goal needs, then report them in the next status. Still NOT covered: anything on the IaaS boxes ([[feedback-no-iaas-changes-lab-only]]), A (9301/9302), SMVMDB3, deleting Profisee entities Connect did not create, saved release folders/backups that another release depends on (park them, do not delete), git push. Related: [[project_lab_multi_release_25r4_plan_2026-12-06]]
