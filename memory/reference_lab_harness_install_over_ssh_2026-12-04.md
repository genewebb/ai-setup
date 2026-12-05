---
name: reference-lab-harness-install-over-ssh-2026-12-04
description: Installing SQL Express, TestAuto and CrewChief on the CorpProxMox01 lab harness VMs over ssh - three traps and the scripts that work
metadata:
  type: reference
---

Lab harness VMs (CPM01-CONNECTH/CRUDH/MATCHINGH, 172.16.10.213/223/233, WORKGROUP, cloned from 9320 so all share one
machine SID) were set up 2026-12-04 over ssh as Administrator (key, jump speedmerchants@10.36.53.176 `nc %h %p`;
`-W` is refused by the jump).

Gene's choices: services run as a LOCAL account `speedmerchants` (admin) with the corp\speedmerchants password, read
in-script from SMVMTR1 CrewChief secrets `UserCredentials:AdminPassword` (= BoxInstallPassword; Scheduler:RunAsPassword
differs). CrewChief secrets copied from SMVMTR1 `C:\ProgramData\CrewChief\secrets` (secrets.json + sealed.json as
files; master and travel passphrase unwrapped with DPAPI LocalMachine and re-wrapped LocalMachine on the harness).

Traps:
1. SQL Server setup over an ssh KEY logon fails in FinalCalculateSettingsAction, "There was an error generating the
   XML document" (exit -2068774911). Run setup.exe as SYSTEM via a one-time scheduled task: works.
2. CrewChief-Setup /VERYSILENT with the `service` task and no /SERVICEACCOUNT loops forever on a message box
   ("Enter the service account as DOMAIN\User"). /SERVICEPASSWORD would be written to Inno's log (it logs its command
   line). Install with /TASKS="clipath" and register the service yourself (New-Service -Credential, delayed-auto,
   sc failure/failureflag, icacls lockdown + (OI)(CI)M grant, machine env CREWCHIEF_SECRETS_FOLDER).
   TestAuto-Setup refuses local accounts for its service: install with /TASKS="" and register it the same way.
3. `powershell -File script.ps1` over Windows OpenSSH did not deliver piped stdin to [Console]::In (hung);
   `-EncodedCommand` does. The Windows cmd line cap (8191) limits -EncodedCommand size: scp the script and use a
   short encoded bootstrap `& 'C:\LabInstall\x.ps1'`. Remote PowerShell errors arrive as CLIXML on stderr.

Each install takes about 10 s. Scripts: session scratchpad harness-user.ps1, harness-sqlexpr.ps1, harness-apps.ps1 +
harness-apps-remote.ps1. Installers in D:\LabSeeds\installers (SQL Express media in sqlexpr\). TestAuto on the
harnesses still needs its own secrets (setup wizard on :8080). See [[project_lab_prometheus_and_three_pack_test_2026-12-03]].
