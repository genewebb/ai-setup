---
name: project_lab_vm_tools_2026-12-08
description: "Lab VM tools 12/08: lab-vm-desktop (pwsh>=7.6 + shortcuts), lab-fastapp-install (MSI from container), lab-harness-ssms, lab-eval-check/rearm; built, run on all 3 pairs incl. SSMS, + lab-harness-apps-update; committed 1a4c4034 + 6f4621ae (local); harness app install still not a workload"
metadata:
  node_type: memory
  type: project
  originSessionId: a3afd16e-966a-4091-80f0-d9de65daa301
  modified: 2026-12-08T23:32:57.768Z
---

Gene asked on 2026-12-08 for desktop icons, a Profisee browser shortcut, SSMS, FastApp Studio, PowerShell 7.6+ with normal and admin terminal shortcuts, and handling of the Windows evaluation expiry.

His decisions:
- The Profisee shortcut opens the cclab name (ExternalUrl/profisee/).
- SSMS goes on the harness VMs, because the SQL VMs are Linux.
- Evaluation: check, then rearm, then rebuild.
- Apply to the packs AND the running VMs.

Built in speed-merchants `CrewChief/packs/tools/generators/lab/gen_lab.py`, folder `workloads/lab/vm`. The pack has 33 workloads; tests 63 OK; Test-Pack PASS.
- `lab-fastapp-install` copies `C:\Profisee\Web\MasterDataMaestroDesktop_x64.msi` out of the running container. It runs last in app-vm-build and in release-new, release-switch, release-fresh and release-record.
- The product name carries the version ("Profisee FastApp Studio 26.2.0", 26.2.0.1196), and its installer puts the desktop shortcut.
- The builds run `lab-vm-desktop` with Role app or harness.
- New reference keys: host PwshMinVersion, SsmsBootstrapperUrl, SsmsInstallPath; app FastAppStudioMsi. They were added to git and to the box data `C:\Deploy\CrewChief-Lab\data` (backup in the session scratchpad lab-before-vmtools-*).

Run 12/08 evening on connect, crud and matching:
- eval-check, fastapp-install (a second run is a no-op) and desktop on the app and harness VMs all succeeded.
- lab-harness-ssms: SSMS 22.13.12503.80 plus the desktop shortcut 'SSMS - cclabN SQL Server' are on all 3 harnesses. A rerun takes 3 s (installed already).
- The matching harness first install hung about 25 min at the VC++ x64 redist burn: its log was empty, while connect and crud took about 12 min. Killing that process left SSMS incomplete (vswhere isComplete 0), and a new install then exits 1.
- `setup.exe repair` hung too; Microsoft documents no repair example. The documented `setup.exe uninstall --quiet --productId Microsoft.VisualStudio.Product.Ssms --channelId SSMS.22.SSMS.Release --noweb` worked, and a fresh install then took 220 s.
- The workload now does this itself: on an incomplete instance it uninstalls, then installs again.

Facts:
- All six VMs had 166 days left and 1 rearm left; the end is about 2027-05-23.
- SQL containers run MSSQL_PID=developer, which does not expire.
- Why there were no desktop icons on the harnesses: the 12/04 hand installs used /TASKS="clipath" (CrewChief) and /TASKS="" (TestAuto), which dropped the installers' desktopicon task.

Committed locally 12/08 with Gene's OK (no push): 1a4c4034 for the VM tools, and 6f4621ae for lab-harness-apps-update.

lab-harness-apps-update (Gene chose check + upgrade):
- It upgrades TestAuto and CrewChief from the newest <App>-Setup-<version>.exe in lab/host:HarnessInstallerFolder = E:\LabSeeds\installers (TestAuto 16.0.18 and CrewChief 16.0.0 copied there 12/08).
- It never downgrades and never does a first install (exit 5). A first install needs secrets, and a PowerShell step's resolved script text is kept in run history (InputText); environmentVariables are not token-resolved.
- The no-op was proven on all 3 harnesses: TestAuto 16.0.18, CrewChief 16.0.0+527f417f.
- The upgrade path is NOT proven (no newer installer). CrewChief builds all say 16.0.0, so builds of one version are not ordered.

TestAuto active-run guard (12/08 evening):
- The old hand scripts' https://localhost:8443/api/workflows/active returns 404. Also, Windows PowerShell 5.1 cannot reach TestAuto's TLS ("unexpected error on send"). So the 12/07 guard never worked: it printed "not available" and went on.
- The right endpoint is api/ExecutionControl/active, which returns {success, data[]}. It is asked from pwsh 7 with -SkipCertificateCheck. No answer means exit 6.
- Proven on 3 harnesses: 0 active runs, and a dead port gives exit 6. Committed 43425eb9 (local, Gene OK).

Open:
- A first harness install is still the 12/04 hand job ([[reference_lab_harness_install_over_ssh_2026-12-04]]).
- Windows PowerShell 5.1 traps: wrap in @() before .Count; cast COM args to [string]. Writing `\b` through the Bash tool into Python produced a backspace character: use chr(92).
