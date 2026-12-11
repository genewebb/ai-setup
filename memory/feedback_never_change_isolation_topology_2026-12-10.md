---
name: feedback_never_change_isolation_topology_2026-12-10
description: "TOP RULE (Gene 12/10) - no change may impact the CorpProxMox01 isolation topology (pinned whole cores, housekeeping CPUs, NUMA nodes, own disks per pair, own SQL instances)"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 45dcd7f6-4acf-4fb5-a942-99828765a094
  modified: 2026-12-10T18:36:33.781Z
---

TOP RULE (Gene 2026-12-10): no change may impact the isolation topology set up on CorpProxMox01.

The topology is what the isolation work (closed 11/24, see [[project_isolation_decisions_2026-11-23]]) and the lab
layout built so that pairs never affect each other:
- host CPUs in `lab/host:HousekeepingCpus` stay the host's (isolcpus, IRQs, systemd); no VM is pinned there;
- each VM gets whole cores (n and n+96), pinned, and no host CPU belongs to two VMs;
- each pair's NUMA node, memory and VM sizes as in `lab/pairs`;
- each pair's SQL and app disks on storage no other pair uses (Gene 12/03: SQL on one disk, app + harness on the other;
  the p2p target keeps SQL + app on its own Disk3, Gene 12/10);
- the 7 SQL instances never shared ([[project_lab_six_sql_instances_2026-12-09]]);
- the host kernel command line, the VM tuning (multiqueue, iothreads) and the lab network forwards.

**Why:** the campaign's numbers are only valid if one pair's work cannot slow another; the isolation verdict
("isolated", 11/23) holds only for this layout.

**How to apply:** before any change on the lab (new VM, new pair, pins, disks, host settings, release moves, tests that
check the layout), confirm it leaves the topology as it is. A new VM only takes free whole cores and storage no other
pair uses. Never weaken a layout test in test_gen_lab.py to fit new rows: if rows break the layout, the rows are wrong.
If a change would touch the topology, stop and ask Gene (AskUserQuestion with a recommendation).
