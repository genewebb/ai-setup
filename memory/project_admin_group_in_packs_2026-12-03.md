---
name: project_admin_group_in_packs_2026-12-03
description: "12/03: team admin group (CORP\\Speed_Merchants / Entra d172f1a9) made Super Administrator by common-admin-group-set after every key set except preflights in lab, install, connect, crud, matching, matching-large; speed-merchants 3447519a + 4309b178 + 56bd37a8, ai-setup bug branch 3930cb6 + 046abd1"
metadata:
  node_type: memory
  type: project
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-03T19:06:12.447Z
---

Gene 2026-12-03: "we want to add this to all our default installations going forward" + "add to the crud, connect, and matching packs".

- Building block `common-admin-group-set` (common pack, REST v1/Accounts). Each pack reads `<family>/environment:AdminGroupName` + `AdminGroupDescription`. Windows packs use `CORP\Speed_Merchants`. Lab uses the Entra object ID d172f1a9-34bb-4d04-8d46-b8b0df1d79d0 (lab/app).
- Placement: right after every `common-api-key-set`, never in a preflight (install: last step of install-configure-new/upgrade). Generator guard tests enforce it (connect, crud, matching, matching-large). Packgen helper: `steps.admin_group_child`.
- Windows proof on SMVM1: a REST-made AD group account (type 0, SID NULL) works. CORP\genewe signed in through the group only, and Profisee auto-created the user row at first sign-in.
- Generators for crud and matching live in ai-setup branch `bug/ai-setup-updates/gene`. gen_matching.py is NOT on ai-setup main. Gene said "keep the same branch". Commits are on that branch; the clone was switched back to main (unpushed 0846d6f there). gen_install.py on ai-setup MAIN is older than the pack (makes install-api-key-set); the bug branch's matches.
- The SMVMTR1 TestAuto Profisee (26.1, /TestAuto) is not a pack instance. The box key gets 401 there, so don't test on it.
- Box SMVMTR1 web data had the workloads and reference keys deployed by hand. matching-large has no folder on this box.

- LIVE PROOF 12/03 19:51 UTC: box-only copy of connect-database-reset (without the SQL-login twin) on SMVM1 restored ConnectBaseline_PDATA_26R4T (11/11, no group) and the group step re-created CORP\Speed_Merchants as Super Administrator. Proof workload deleted.
- SMVMTR1 box reference data changed 12/03 (Gene OK): connect/crud/matching environment ProfiseeVersionCode 26R3T to 26R4T, ProfiseeVersionNumber 26.3.0 to 26.4.0 (SMVM1 runs 26.4.0.451); install left 26R3T. Backup in scratchpad before-version-26R4T-20261203. Only Connect has 26R4T backups on SMVMDB1; crud and matching need <family>-base-create, and every family needs <family>-setup for 26R4T workflows. Connect lane keys (AppHost, Container*, SqlAuthMode, SqlSignIn, RunWith, Providers) added to box data (backup before-connect-keys-20261203).
- Engine fix: run preflight probed steps whose runWhen is false (SQL-login twin, "Login failed for user ''"), blocking every Windows-lane Connect reset since 11/25. Fixed with CapabilityAdvisor skippedByRunWhen + CapabilitySubsystemRegistration.RunWhenSkips; Gene committed and pushed it inside "update network" 4c8de346. Needs CrewChief deploy.

**Why:** a restore puts back the backup's accounts, so the group has to be re-added after each restore.
**How to apply:** a new pack that sets the key after a restore or build also calls admin_group_child. To change the group, edit reference data, never a workload. Related: [[project_lab_names_signin_cert_2026-12-02]] [[feedback_api_key_after_every_restore_configure]]
