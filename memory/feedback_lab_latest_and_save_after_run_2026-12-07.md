---
name: feedback-lab-latest-and-save-after-run
description: "Standing rule (Gene 12/07) - keep lab harnesses on newest TestAuto + CrewChief and pairs on newest OS + SQL images, and save the lab state after every run for the next one"
metadata:
  node_type: memory
  type: feedback
  originSessionId: fe1d5f03-755d-4363-901a-126f6cfa7be4
  modified: 2026-12-08T03:25:00.414Z
---

Gene 2026-12-07 22:24: "Always update the lab to the latest version and save them for the next run."

Scope (Gene, via AskUserQuestion): **TestAuto + CrewChief** on every lab harness (connect, crud, matching) and **OS + SQL images** (newest Windows Server base and Linux SQL Server container). NOT Profisee builds: each release's set stays pinned by digest unless Gene asks.

**Why:** 12/07 the harnesses drifted (connect/crud TestAuto 16.0.16, matching 16.0.18), and saves were missing for 9 release/pack cells, so a next run could not start from a known state.

**How to apply:**
- Before a lab run: check that each harness runs the newest TestAuto and CrewChief build, and upgrade any that lag.
- After a lab run: save the run's state for the next run. That means `lab-save-backup` of the Profisee DB and the pack base files, off-box in E:\LabSeeds (D: is full).
- New sets use the newest OS and SQL container images.

Related: [[project-lab-multi-release-25r4-plan]], [[feedback-lab-version-switch-save-first]]
