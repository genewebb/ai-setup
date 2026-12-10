---
name: project-cpti-run-all-workloads-169077
description: "ADO story 169077 \"CPTI: Run All Workloads on CorpProxMox01\" = 5 releases x 4 runs (20 tasks); standard sizes 1M all packs, 10M Matching only; 26R4P = official 26R4 pre-release (26R4T was lab-pack testing)"
metadata:
  node_type: memory
  type: project
  originSessionId: 3a83bf6f-afee-4a85-b4c7-2c7bb4d28940
  modified: 2026-12-08T14:48:42.421Z
---

ADO User Story 169077 (Products, created 2026-12-08, Active, Gene) has 20 child Tasks 169079-169098:
releases 26R4P, 26R3, 26R2, 26R1, 25R4, each with Matching 1M, Matching 10M, Connect 1M and CRUD 1M.

Gene's decisions on 2026-12-08:
- Standard test sizes: every pack runs at 1M; only the Matching pack also runs at 10M. Don't propose Connect/CRUD 10M.
- 26R4P = the official 26R4 pre-release test runs. 26R4T was only for testing the lab packs. These are different builds: don't rename one to the other.

**Why:** release-over-release perf history on the CorpProxMox01 lab ([[project-lab-multi-release-25r4-plan]]).
**How to apply:** use these release labels and sizes in lab status tables and task updates. When asked to "review" this story, list the tasks; don't push edits to ADO unless asked.
