---
name: feedback-lab-pack-base-paths-2026-12-04
description: "How each pack's Profisee base is made on a container lab pair (Gene 12/04) - connect/matching from an empty DB, crud by restore; Configure fixes machine names; save configured pairs"
metadata:
  node_type: memory
  type: feedback
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-04T13:28:57.038Z
---

Gene 2026-12-04 08:28, on how each pack gets its Profisee base on a container pair:
- **Connect**: start from an empty (freshly configured) DB, then import + reference data.
- **Matching**: start from an empty DB, import the model, reference data, strategies and other settings.
- **CRUD**: MUST start from a DB restore: it has an entity with 10M records that stewardship is tested against.
- Running the Profisee configuration manager after a restore "fixes all of the machine names" (meta.tSystemCluster etc.).
- Goal: build containers/pairs already preconfigured and SAVE them (start points / snapshots), so the configure work is not redone every time.

**Why:** Gene owns the pack design; seeds from Windows boxes are only needed where data volume makes a rebuild impractical.
**How to apply:** Connect and matching CAN be built from an empty DB (Gene's word: "can"); crud MUST be restored, then Configure. Restore + Configure is acceptable for any pack since Configure fixes machine names. After a pair is configured with its base, save it (lab-start-point / saved start point) and reset from it. See [[project_lab_prometheus_and_three_pack_test_2026-12-03]].
