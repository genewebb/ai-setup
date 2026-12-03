---
name: reference_matching_index_skip_stamp_order_bug_2026-12-02
description: "Records with complete match data left untouched (NULL Match Status, not in matching.gRecord_3) during continuous creates = Profisee matching index bug, fixed by matching commit 28abed1da (11/12); SMVM2 26.4.0 build 9201562ec (11/10) lacks it"
metadata:
  node_type: memory
  type: reference
  originSessionId: d3191ff8-4d3f-41f3-bc14-308d13424519
  modified: 2026-12-02T15:38:14.719Z
---

Diagnosed 2026-12-02 on SMVM2/SMVMDB2 (26R4T, 1M Matching pack, after-3c DB).

- Two kinds of NULL Match Status after 3b/3c continuous creates:
  1. Data: no rule set of the RetailClient strategy has all its fields filled (all 6 rule sets BlankType=0). 2,826 of 2,828 in 3c. Not a bug; source-data sparseness (Credibly 12%).
  2. Bug: complete records never indexed. 3c 2 (500211337, 500263951), 3b 2, plus 5 golden records: 9 rows of data.tRetailClient missing from matching.gRecord_3 (RecordId). Load + Scenario 2 = 0.
- Mechanism: a save is stamped (t$DataTransaction.EnterDTM = row $ValidFromDTM) when it begins but draws its ID later, so IDs and stamps can be out of order. Deployed IndexPageReader builds the read window from the FIRST ID's stamp and the LAST ID's stamp. Missed txn stamped after the window's last ID (103002 vs 103003, 105520 vs 105521, 108928 vs 108929), or before the first ID (161565 vs 161564, so it is already in the "previous" snapshot and EXCEPT drops it). Indexing status row says Finished, the bookmark moves on, and the record is lost for good.
- Fix: matching repo `28abed1da` "Read transaction ranges at their latest stamp, not the last ID's" (josh.machol, committed 11/12), plus follow-ups 080b5ecb5, 8100cba45 and AB#167863/167865/167983. Deployed SMVM2 Matching dll 1.0.2.0+9201562ec (11/10): fix NOT in it.
- Check: `SELECT ... FROM data.vRetailClient v WHERE NOT EXISTS (SELECT 1 FROM matching.gRecord_3 g WHERE g.RecordId=v.ID)`. Strategy JSON: matching.tMatchingStrategy.Configuration via SqlClient.
Related: [[reference_postrun_collection_slow_dns_outage_2026-10-29]].
