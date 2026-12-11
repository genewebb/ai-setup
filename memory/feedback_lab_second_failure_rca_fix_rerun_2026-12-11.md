---
name: feedback_lab_second_failure_rca_fix_rerun_2026-12-11
description: "Lab campaign rule (Gene 12/11): when a cell fails a second time, do a root cause analysis, fix it (code + deploy authorized), and rerun until it passes; never just mark red and skip"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 23afe883-30de-48c6-a04d-eceab360866e
  modified: 2026-12-11T18:56:44.639Z
---

When a lab test cell fails its second time, do a root cause analysis and fix the cause. Code changes and deploys are authorized. Then rerun the cell, and keep fixing and rerunning until it passes. Gene's answer (12/11): "Fix and keep rerunning".

**Why:** A red cell that is only skipped leaves a hole in the release x workload results. Gene wants every cell measured, and failures found in lab runs are often harness or test bugs, like the 12/10 Stewardship create-code collision.

**Two tries only (Gene 12/11):** a first failure gets one automatic retry. Never start a blind third try. After the second failure, a rerun happens only after a root cause analysis and a fix. Gene let CRUD 26R4P BR try 3 finish because it runs on the fix from failure 2.

**How to apply:**
- This supersedes the older rule "on a cell's second failure mark it red, skip, and notify Gene". It also supersedes Gene's same-day "no retry after CRUD 26R4P BR try 3".
- The NewHardwareTest driver still does not retry a second failure by itself. It sets the cell's dependents to blocked, not skipped. Claude does the RCA when the RED line shows up.
- After the fix, requeue the red cell (reset tries to 0 by a board edit under the mutex) and its blocked dependents.
- A Matching rerun still restores its start backup first.
- Tell Gene the root cause and the fix.

Related: [[project_new_hardware_test_campaign_2026-12-09]] [[feedback_rerun_scenario_from_its_start_backup]]
