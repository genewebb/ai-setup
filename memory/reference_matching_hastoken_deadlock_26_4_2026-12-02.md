---
name: reference_matching_hastoken_deadlock_26_4_2026-12-02
description: "1M Scenario 1 on SMVM2 build 26.4.0.746 (matching d41a54c66) fails: SaveHasTokensAsync deadlocks (382 in 13 min), strategy cancelled; TestAuto wait step still green"
metadata:
  node_type: memory
  type: reference
  originSessionId: d4de1813-b7bf-4570-9cc5-4c5aa909ee75
  modified: 2026-12-05T13:05:33.033Z
---

2026-12-02 SMVMTR2 1M rerun (CrewChief run bab7c1df, TestAuto exec 10000643): Scenario 1 TestAuto steps all green, CrewChief "Check Matching Ran" failed (0 of 1M with match status).

Evidence (smvmdb2 Profisee):
- monitor.tActivity ids 6,7 "Strategy RetailClient for Transaction: 38" Failed 17:11-17:24 UTC.
- logging.tSystemLog: "AttributeIndexer failed for IAC 4 ... deadlock victim", then "Job N failed. Cancelling strategy c3089630-...".
- system_health: 382 deadlocks 17:11-17:24, keylock X on matching.gHasToken_46_0 / _50_0; statement = SaveHasTokensAsync's INSERT gToken_0 WHERE NOT EXISTS + INSERT gHasToken (GraphIndexer.TokenLock.cs).

Cause (code read, matching repo): commit f3ef33233 (11/11, AB#166459) changed SaveHasTokensAsync from plain bulk copy (build 9201562ec, 1M ran fine) to resolve-tokens-by-text inside a transaction under a Shared token applock; parallel SaveTokens blocks deadlock. SaveTokensBlockFactory retries 1205 only once after 1 s.

Reproduced 12/02 rerun (18:56 UTC, run 2): activities 6 and 7 Failed 19:01-19:15, Check Matching Ran failed again. Write-up for Nathan: C:\scratch\matching-deadlock-2026-12-02\writeup-for-nathan.md (+ log excerpt, 2 .xdl). The 1M chain is blocked until matching has a fix.

Run 3 (19:36 UTC, TestAuto exec 10000645, new TestAuto deployed 14:11 EST): Failed again (activities 6, 7 Failed 19:54). The fix PROVEN live: step 4 'Wait for Matching Scenario To Finish' went red and the workflow stopped. CrewChief gets only "1 of 1 record(s) failed"; the reason text is only in the TestAuto step log.

Gene sent Nathan the write-up 12/02 ~14:57 EST.

Fix: matching b2b4f217b (PR 28979, AB#168763, merged 12/03: token lock held on one session per page save). 12/04 found it installed on SMVM3 only; SMVM2 still d41a54c66; Gene installing on SMVM2, then rerun `matching-test Size=1M` on SMVMTR2. 12/05 FULL 1M CHAIN GREEN on b2b4f217b + TestAuto 16.0.4.0 (S2 rerun 21:58, 3a, 3b, 3c done 13:04 UTC 12/05; 3c collection ~12 h, 2,826 Failed = all uncomparable sparse records). Final DB: 31,245 unmatched, all uncomparable; 0 comparable left unmatched. 12/04 VERIFIED on SMVM2 b2b4f217b: 1M S1 green (TestAuto wf 10000686, exec 10000646, 18:53-19:30 UTC; 971,877 matched, 200,039 golden, 28,123 unmatched = identical to 9201562ec run). Note: SMVMTR2 TestAuto service had logon failure after 12/03 deploy (fixed by Gene); runs need ProfiseeVersionCode=26R4T. Check build: ProductVersion of `\\SMVM2\c$\Program Files\Profisee\Master Data Maestro Server\26.4.0\Services\Matching\Profisee.Platform.Services.Matching.Core.dll` carries the commit sha.

TestAuto gap (fixed + committed by Gene 77036024 "fix status checks for matching", 12/02: MatchingRunFailureCheck + MatchingStrategyPollingScenario reads monitor.tActivity after Idle; Service='Matching' confirmed on the failed rows): MatchingApiStatusPoller only waits for IdleStatus = "Idle"; a failed/cancelled strategy is also Idle, so the step passes. See [[feedback_red_is_red_declared_inputs]].
