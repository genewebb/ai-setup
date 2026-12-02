---
name: project-smvmdb3-matchupdate-2026-11-26
description: "SMVMDB3 10M Matching DB, 2.5M match-attribute updates via Mutation tool AddToExisting backfill + Profisee staging table RetailClient_Upd; staged 11/26, merge EXEC pending (Gene)"
metadata:
  node_type: memory
  type: project
  originSessionId: dc035f8b-1d85-47bb-9d9f-9160554146b4
  modified: 2026-11-26T17:44:08.926Z
---

2026-11-26 SMVMDB3 (Profisee DB, RetailClient 12,000,744 = 10M source sys 1-5 + 2M golden sys 7).
Data Generation And Mutation has NO update-in-place mode. Workaround that works: seed a work table
(MatchUpdWork DB) with existing records as uniques, then run AddToExisting with new system UPD ClonesPerUnique 1;
the backfill clones each seed, and the clone's OriginalRecordId1 is the Profisee Code to update.
Files: \\SMVMDB3\c$\Deploy\TestDataGenerationAndMutation\shapes\ (RCUpd25Mv2.json, RCUpd_Seed.sql, RCUpd_Verify.sql,
RCUpd_StageLoad.sql, RCUpd_PostMerge.sql).

Traps found:
- The Merge staging table RetailClient_Merge has ApplyNulls=1 on all 41 attributes, so a sparse load wipes them.
  Gene created RetailClient_Upd (ApplyNulls=0).
- The DB collation is CI, so a Typo case flip can be the only change in a row. MaxAttributeChanges 0 plus HomeEmail
  EmailDomainSwap-only gives every row a guaranteed real change.
- Uniques.Count must be >= 1, so the run makes 1 synthetic unique with code = ceiling+1, which COLLIDES with a live
  Profisee code. Stage only clones of the seeded rows.
- `--test-mode` skips the backfill, so pilot with a real 1K run instead.
- Merge proc needs a Profisee Batch Integration Admin; CORP\AGeneWe is not a Profisee user there.
- sqlcmd needs -I (QUOTED_IDENTIFIER) to insert into stg tables.

Status 11/26 12:45: full 2.5M staged (Slice=All), pre-flight passed (IsNew 0, invalid 0, no-net-change 0), merge NOT run.
Gene backing up the Profisee DB first, then runs `EXEC @rc = stg.pRetailClient_Upd`. After that, run RCUpd_PostMerge.sql with
vars WorkTable=RCUpd25Mv2 Slice=All Expected=2500000; PASS needs Checked = MatchFieldsAppliedCI = NonMatchUntouched = 2.5M.
Related: [[feedback-use-testdata-mutation-engine]]
