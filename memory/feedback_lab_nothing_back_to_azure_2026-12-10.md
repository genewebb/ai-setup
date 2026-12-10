---
name: feedback_lab_nothing_back_to_azure_2026-12-10
description: Lab data never goes back to IaaS/Azure (SMVMTR1 E:\LabSeeds included); saves and start points stay on the lab host
metadata:
  node_type: memory
  type: feedback
  originSessionId: 3b57d660-f623-4d88-9f15-d67a6cbf3dba
  modified: 2026-12-10T15:42:40.953Z
---

Gene 2026-12-10 10:13: "We should not be copying anything back to IaaS or Azure at this point." He also said SMVMTR1 has nothing to do with lab jobs.

The lab CLI (C:\Deploy\CrewChief-Lab) runs on SMVMTR1, an Azure VM. Because of that, `lab-save-backup` copied each save to SMVMTR1 E:\LabSeeds, and `lab-app-attach` pulled start points from there. Both transfers crossed the Azure-to-lab link at 4-17 MB/s.

**Why:** Lab and IaaS have diverged, and lab data belongs on the lab. Copies across that link are slow and fill SMVMTR1's disks.

**How to apply:**
- Never plan a lab save, start point or bulk copy to SMVMTR1 or any Azure storage.
- Keep lab backups on the pair's SQL VM or on the lab host (for example /mnt/disk9).
- Treat E:\LabSeeds as legacy.
- The campaign driver (Drive-Campaign.ps1) runs no `lab-save-backup` and no `lab-app-attach`.

State on 12/10 10:47:
- `lab-save-backup` now saves to the lab host: `lab/host:SaveFolder` = /mnt/disk9/LabSeeds/<pair>. The host pulls the file from the SQL VM using its own key, `~/.ssh/lab_vm_ed25519`.
- Gene's W2: delete D:\LabSeeds and E:\LabSeeds on SMVMTR1 once the sets and the ModelSource seed read from the host.

Related: [[project_new_hardware_test_campaign_2026-12-09]], [[feedback_no_iaas_changes_lab_only_2026-12-06]].
