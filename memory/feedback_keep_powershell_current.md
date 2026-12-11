---
name: feedback_keep_powershell_current
description: Always keep PowerShell 7 current on every Windows box that runs scripts; never leave a box on Windows PowerShell 5.1 only
metadata:
  node_type: memory
  type: feedback
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-04T22:02:41.386Z
---

Gene 2026-12-04: "always keep powershell current". Every Windows machine that runs our scripts (harnesses, test
servers, container VMs, SMVMTR1) gets the newest PowerShell 7 that ships as a Windows MSI, in place of relying on
Windows PowerShell 5.1. When touching a box, check `pwsh` exists and is current; upgrade it if not.

**Why:** the CorpProxMox01 lab harnesses had only 5.1. Pack scripts use PS7-only parameters
(`Invoke-WebRequest -SkipCertificateCheck -SkipHttpErrorCheck` in common-health-wait), so every health check failed
silently and preflight looked like a slow Workflow service for hours.

**How to apply:**
- Check: `(Get-Item 'C:\Program Files\PowerShell\7\pwsh.exe').VersionInfo.ProductVersion`; compare with
  `https://api.github.com/repos/PowerShell/PowerShell/releases` (newest non-prerelease that has a `win-x64.msi` asset).
- 7.7.0 (2026-11-10) ships no Windows MSI (zip + msixbundle only). Gene chose the newest MSI release: 7.6.10 LTS.
  MSI kept at `D:\LabSeeds\tools\PowerShell-7.6.10-win-x64.msi`.
- Install: `msiexec /i <msi> /quiet /norestart ADD_PATH=1 ENABLE_PSREMOTING=0 REGISTER_MANIFEST=1`; verify signer is
  Microsoft (Get-AuthenticodeSignature) before copying to a box.
- Never upgrade on a box while a measured run is active. A new box build includes PS7 from the start.
- Installed 7.6.10 on 2026-12-04: lab harnesses .213/.223/.233 and container VMs .212/.222/.232; SMVMTR1 already 7.6.10.

- 2026-12-10: lab-vm-desktop (gen_lab.py WIN_DESKTOP) read releases/latest and broke on 7.7.1 ("no win-x64 MSI"); it now
  takes the highest stable version with a win-x64 MSI from the last 30 releases (7.6.11 on 12/10). Uncommitted.

Related: [[project_lab_prometheus_and_three_pack_test_2026-12-03]], [[reference_lab_harness_install_over_ssh_2026-12-04]].
