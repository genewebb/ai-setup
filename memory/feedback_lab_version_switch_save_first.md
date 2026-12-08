---
name: feedback_lab_version_switch_save_first
description: "Standing rule (Gene 12/06): every tested Profisee release stays on the lab pair beside the others; going back = lab-release-switch (stop/start containers, no rebuild); 26R4 = latest build"
metadata:
  node_type: memory
  type: feedback
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-06T12:17:50.454Z
---

Gene 12/06: going back to any tested release (26R3, 26R4T, ...) must be quick and easy, only starting containers or VMs, never a rebuild. Park design Gene chose: a second SQL container per release (not a database rename).

Built 12/06 (speed-merchants edb4fe49 + 34ce8d9f, lab pack generator gen_lab.py):
- lab-release-new Pair From Release Set: parks From's Profisee container as profisee-<from> (stopped) and its files as C:\ProfiseeFiles.<from> / .start.<from>; copies From's whole SQL Server (data + log disks, real copies of mdf/ldf, reflinked .bak) to /sqldata/releases/<rel>, /sqllog/releases/<rel>; new compose project profisee-sql-<rel>; runs + configures the set's image on the copy (upgrade); key, admin group, start point; sets harness <pair>/environment ProfiseeVersionCode (upper case) and ProfiseeVersionNumber.
- lab-release-switch Pair From To: read-only checks on both VMs first, then stop/rename/mirror, SQL containers swapped, WaitHealthy, harness code set.
- State on the VMs: SQL ~/crewchief/profisee-sql.releases (release -> project) and .active (engine SqlContainerScripts.ProjectOf follows it for every lab SqlContainer step); app C:\ProgramData\CrewChief-Lab\release.txt.
- Release names lower case: 26r3, 26r4t (TestAuto codes 26R3, 26R4T).
- A pack Deploy with lab/sql DataMount root while another release is active would point that release at the root folders: never run lab-sql-vm-build/Deploy on a pair with releases.

Still: save the start point off-box (lab-save-backup) before risky changes; a switch still needs Gene's pair-change OK. 26R4 = LATEST build at switch time (acr_builds.py latest; 12/06 latest = profiseeplatformdev 2026r4.0-win25 f99253e3b245, already in <pair>-26r4t sets).

**Why:** Gene 12/06: "I want to easily go back to 26R3 (or any version that we test) ... as a standing rule"; "without rebuilding anything just start containers or vms"; "When we go to 26R4 use the latest build".
**How to apply:** new release on a pair = lab-release-new; back = lab-release-switch; then <pair>-setup on the harness once per new release. Related: [[project_lab_prometheus_and_three_pack_test_2026-12-03]]
