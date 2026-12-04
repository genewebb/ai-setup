---
name: project_scorecard_run_time_view_2026-12-03
description: "Scorecard \"Run time\" view (start/end/took per operation) approved 12/03 for CRUD Batch, Connect, Matching Latency; Stewardship excluded; Connect also gets workflow-run timeline"
metadata:
  node_type: memory
  type: project
  originSessionId: 5cd75673-9d2b-457a-b45b-756b873ec375
  modified: 2026-12-03T21:05:40.957Z
---

12/03 Gene approved mockup v2 (artifact CcVZR2Poin17ox5aZ25Rpm): add a "Run time" Show/Across mode on
CRUD Batch, Connect, Matching Latency: bar per series from zero ("1M · 58m 12s"), change table with
records/start/end/took/rate. "Time like matching" = start, end and how long X records took.

- Data shape (11/06 prod copy, speedmerchants_prod_20261106 on CORPLTR94): Batch/Connect/MatchLatency = 1 operation
  per execution; Stewardship = 5 concurrent ops, time-boxed ~60 min, so Run time greyed there (Gene: leave out).
- Workflow links: Batch 0/119, Connect 112/116, Matching 23/54. Gene chose to ALSO add a Connect workflow-run
  timeline (Export then Import on one axis per workflow run).
- No SQL: summaries already hold StartTime/EndTime/ElapsedTimeMs.

**Why:** v1 mockup assumed several ops per execution and was wrong; always check data shape before mocking.
**How to apply:** took = first request start to last request end (same span as Throughput). Related [[project_matching_scorecard_wizard_2026-10-29]].
