---
name: reference_lab_guest_agent_reply_collision_2026-12-11
description: "qm guest exec on lab harness VMs can return another caller's output (driver polls); use a nonce and read results back from a file"
metadata:
  type: reference
---

On the CorpProxMox01 lab, `qm guest exec` (and Invoke-Harness.ps1, which uses it) on a harness VM can return the output of another call. The campaign driver polls the same VM, so a reply may carry its "TASK Running" text or another nonce. Seen many times on the crud harness 9423 on 12/11.

How to apply:
- Start every remote script by printing a fresh nonce, and accept the reply only if it carries that nonce. The scratchpad helper hx.ps1 retries a read-only command up to 4 times.
- For a change, write the result to a file on the VM and read the file back with a new nonce. Never retry a change blindly.
- A single "guest-exec-status got timeout" is usually transient: ping the agent, then retry once.

Related: [[reference_lab_host_ssh_allow_rule_2026-12-09]] [[project_new_hardware_test_campaign_2026-12-09]]
