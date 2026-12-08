---
name: reference-lab-cli-is-crewchief-lab-cli
description: "Lab workloads run with C:\\Deploy\\CrewChief-Lab\\cli\\crewchief.exe (release-aware build 12-06), NOT C:\\Deploy\\CrewChief\\cli (12-04, no .active support); crewchief resume does not keep --param values"
metadata:
  node_type: memory
  type: reference
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-07T01:49:13.843Z
---

Lab runner on SMVMTR1: CLI `C:\Deploy\CrewChief-Lab\cli\crewchief.exe` (16.0.0+8075140a, built 2026-12-06 03:55, has SqlContainer ProjectOf = follows `~/crewchief/<project>.active` on the SQL VM) with `--data-folder C:\Deploy\CrewChief-Lab\data`. Logs: `C:\Deploy\CrewChief-Lab\cli\logs`.

`C:\Deploy\CrewChief\cli` (16.0.0+078785cd, 12-04) is SMVMTR1's own (IaaS) CLI: older, its SqlContainer steps target the base project and fail on a pair whose active release is another project ("no running sql container for this project"). 2026-12-06 evening I used it by mistake; the twin build failed at CreateDatabase.

`crewchief resume <runId>` does NOT keep the original run's `--param` values: pass them again or it runs with the workload defaults. It refuses a resume when the workload's step list changed (shape guard).

Related: [[project_lab_multi_release_25r4_plan_2026-12-06]], [[project_lab_names_signin_cert_2026-12-02]]
