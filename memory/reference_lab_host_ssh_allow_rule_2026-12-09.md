---
name: reference-lab-host-ssh-allow-rule
description: Auto-mode classifier blocked CorpProxMox01 host/lab SQL access; fixed 2026-12-09 with profile key LabHostSshKey + permissions.yaml allow rules for ssh -i that key
metadata:
  node_type: memory
  type: reference
  originSessionId: 4946bac9-ff53-4537-a126-6d8d175f067f
  modified: 2026-12-09T14:41:41.056Z
---

On 2026-12-09, auto mode's classifier blocked ssh to the CorpProxMox01 host with the harness key and SQL reads inside the lab containers ("Unauthorized Access", "Undermining Oversight"), even though `Bash(*)` and `PowerShell(*)` are allowed. Gene: "You should have full access to all of this".

Fix (ai-setup, uncommitted on main at the time):
- profile key `LabHostSshKey` = `C:\ProgramData\TestAutoIsolation\ssh\corpproxmox01_tai_ed25519` in `C:\Deploy\Setup\ProfileMachineConfig.md` (SMVMTR1 only);
- key added to `$script:AIKeys` in `lib\MachineConfig.psm1` and `$global:GeneMachineAIKeys` in the pwsh profile;
- `claude\permissions.yaml` allow: `Bash(ssh -i {LabHostSshKey}:*)`, `PowerShell(ssh -i {LabHostSshKey}*)`; applied with Install-AIMachine (revision 3DF9B06D8023). Works in the running session without a relaunch.

How to apply: start the Bash command with `ssh -i C:/ProgramData/...` (a compound that starts with `cat > file` is not matched). Run SQL in a lab container with `qm guest exec <vmid> --pass-stdin 1 -- bash < script.sh`, where the script uses the container's own `$MSSQL_SA_PASSWORD`. Never read passwords out of files such as `D:\tmp\RoyalTs.md`: that was the blocked pattern.

Related: [[reference-corpproxmox01-sharedfiles-mount]], [[reference_lab_vm_corp_ips_direct_access_2026-12-08]].
