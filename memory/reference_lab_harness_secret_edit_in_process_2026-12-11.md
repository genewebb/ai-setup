---
name: reference_lab_harness_secret_edit_in_process_2026-12-11
description: How to change one value in a lab harness CrewChief Local Secrets store without printing secrets (pwsh + DPAPI LocalMachine master.json + LocalSecretStore); Invoke-Harness is PowerShell 5.1 and cannot load the assemblies
metadata:
  node_type: memory
  type: reference
  originSessionId: 23afe883-30de-48c6-a04d-eceab360866e
  modified: 2026-12-11T17:55:49.207Z
---

Lab harness CrewChief stores (C:\ProgramData\CrewChief\secrets, machine-shared, DPAPI LocalMachine) are separate from SMVMTR1's store: Gene updating SMVMTR1 does not reach 9413/9423/9433. On 12/11 the Snowflake Username mismatch there caused Snowflake JWT error 390144 on every lab Snowflake cell.

Only edit them when Gene authorizes it (12/11: "You can fix secrets on all labs").

Recipe (script C:\LabRuns\fix-snowflake-user.ps1 on each harness; source in session scratchpad, holds no secrets):
- Invoke-Harness runs Windows PowerShell 5.1: Add-Type of C:\Deploy\CrewChief\cli\CrewChief.Data.dll throws ReflectionTypeLoadException. Write the inner script to a file from base64 and run it with C:\Program Files\PowerShell\7\pwsh.exe -File.
- Master: ProtectedTextFile(master.json, DpapiPassphraseProtector(LocalMachine)).TryLoad(). Never pass the master or any secret on the ssh/qm command line (logged on the lab host).
- Export(master) returns a single-element array; parse with Newtonsoft (DateParseHandling None), set the value with JValue.CreateString (a raw string assignment fails), Import(json, master, GetStatus().Profile), re-export to verify. Import is a whole-store rewrite: copy secrets.json aside first.
- After a Snowflake user change, re-run the release's Connect Snowflake baseline refresh: each Connect run resets to the baseline, which holds the old service configuration.

Related: [[project_new_hardware_test_campaign_2026-12-09]] [[reference_lab_host_ssh_allow_rule_2026-12-09]]
