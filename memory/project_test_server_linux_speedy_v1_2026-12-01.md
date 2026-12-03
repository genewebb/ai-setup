---
name: project_test_server_linux_speedy_v1_2026-12-01
description: "12/01 Gene: test server (TestAuto+CrewChief) must move to Linux soon; weighing Speedy v1 (parity only, dial etc. to v2) vs porting both; analysis doc in vault"
metadata:
  node_type: memory
  type: project
  originSessionId: 7f9768c2-b21c-414a-9205-b6eb0cddb9ba
  modified: 2026-12-02T01:20:06.218Z
---

On 2026-12-01 Gene said the test server, which runs TestAuto and CrewChief, must move to Linux soon. CrewChief and TestAuto must keep working on both Windows and Linux until Speedy replaces them.

Lab layout:
- Linux boxes are database images only (SQL Server on Linux).
- The Profisee application runs on a Windows VM.

Gene is weighing two paths:
- finish a Speedy v1 that matches CrewChief and TestAuto, with new features (dial up/down, lane B, ramp, fleet) moved to v2;
- port CrewChief and TestAuto to Linux as a stop gap.

Gene says Speedy requirements already cover most of TestAuto and about 80% of CrewChief.

**Why:** a port would be thrown away once Speedy ships, so it only pays off if Speedy v1 is far away.

**How to apply:**
- Analysis doc: `Q:\Work\Work\99 Documentation\speed-merchants\architecture\CrewChief-Container-Deploy_2026-12-01.md`, sections 8-11.
- My recommendation: a 1-2 day Speedy lab-round probe, then re-cut v1.
- v1 must keep the lane-A worker channel and the Windows agent. It must also port the CrewChief SSH, SqlContainer and Proxmox steps (11/25-12/01), which Speedy lacks.
- Speedy's last donor sync is `fb647e70` (10/31) and `caf1f93c` (11/11).
- **DECIDED 2026-12-01 20:26 EST:** no Linux port. TestAuto and CrewChief keep running on IaaS (Windows) machines to drive testing until Speedy replaces them. Don't propose Linux porting work for TestAuto/CrewChief.
- Related: [[project_worker_channel_adr_2026-09-25]], [[project_crewchief_container_steps_2026-11-25]].
