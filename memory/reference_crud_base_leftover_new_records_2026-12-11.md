---
name: reference_crud_base_leftover_new_records_2026-12-11
description: "Lab CRUD base backup holds 2,716 leftover \"<code>_New\" TDATA records from 10/14; root cause of the stewardship 8603 collisions (not repeated picks)"
metadata:
  node_type: memory
  type: reference
  originSessionId: 23afe883-30de-48c6-a04d-eceab360866e
  modified: 2026-12-11T19:12:46.855Z
---

The lab CRUD base database (Profisee DB, entity TDATA, 26R4P checked on 12/11) holds 2,716 records with IDs 10000001-10002716. Each one is a `<code>_New` record entered on 2026-10-14, left behind by a run before the base was taken. Each crud-base-reset restores them.

StewardshipFilterScenario used to create `<source code>_New`. A random source pick that hits one of those 2,716 sources fails with Profisee 8603 "member already exists". Evidence: the failing codes 17901934_New (try 1) and 10649598_New (try 2) both exist in the base with EnterDTM 2026-10-14. Try 3 showed 0 repeated source picks in 1,788 creates.

The hit is random, so the run fails some of the time and a retry can pass.

The 12/11 fix gives each created code a 10-hex random part: `<code>_<hex10>_New` (uncommitted, in StewardshipFilterScenario.cs). Base cleanup (Gene 12/11 14:40): RENAME each leftover to a new number code above the highest number code. Not delete: the 26R4P base would drop to 9,999,352 TDATA rows (an old run deleted 648 originals), below MIN_TDATA 10M. Not strip '_New': 2,715 of the 2,716 originals still exist, so codes would duplicate. Done by a new crud-base-create step 'Rename Leftover Test Records' (gen_crud.py, REST PATCH v1/Records/TDATA?IsUpsert=false with CurrentCode = old code, Code = new). The CurrentCode body shape comes from Profisee docs; check it live on one record before trusting it.

Related: [[feedback_lab_second_failure_rca_fix_rerun_2026-12-11]] [[project_new_hardware_test_campaign_2026-12-09]]
