---
name: feedback-lab-status-format
description: "Gene 2026-12-07 10:22: lab multi-release status every 15 min = ONLY a table Release | Matching | CRUD | Connect (all releases 25R4..26R4T as rows, x = 1K test set passed) plus at most 2 short lines (running now, blocker)"
metadata:
  type: feedback
---

Gene 2026-12-07 10:21-10:22: "Give me a table with the release as the first column then Matching, CRUD, Connect and put an x in the ones that are done", "put all releases in there", "Good that is the status I want going forward every 15 minutes".

Earlier (12/06): only 25R4/26R1/26R2 with done/left per version; superseded by the table.

**Why:** Gene wants a glanceable view of which release x test set is green.
**How to apply:** every 15 minutes (cron 7,22,37,52) post only the table (rows 25R4, 26R1, 26R2, 26R3, 26R4T; x = that 1K test set passed on that release) and at most two short lines under it (running now, blocker needing Gene). Detail only when Gene asks. Related: [[project_lab_multi_release_25r4_plan_2026-12-06]]
