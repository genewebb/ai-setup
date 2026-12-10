---
name: project-speedy-pack-run-wizard-2026-12-07
description: "Gene's 12/07 task queue after lab 26R2 matching: pack docs, C# port of pack generators as a Speedy \"start a standard run\" wizard, new stream goal, requirements, build plan (no build)"
metadata:
  node_type: memory
  type: project
  originSessionId: 153023dc-552e-4a28-85e5-328e54c32802
  modified: 2026-12-08T02:32:32.004Z
---

Queued 2026-12-07 21:26, to start when the lab multi-release 1K table is complete (last cell: 26R2 matching):

1. Update pack documentation: CrewChief in-app Packs help (Documentation/60-74), Test Lab help pages, the Lucid lab diagram, and a published claude.ai artifact page.
2. Review all pack generator code (speed-merchants CrewChief/packs/tools/generators common/connect/lab; ai-setup skills crewchief-matching-pack, crewchief-crud-pack, crewchief-install-pack) for a C# port.
3. Add a new goal to the speedmerchants stream board (next open id, G49 if free).
4. Write the requirements (RequirementDesign standard, requirements-writing skill).
5. Write the build plan. Do NOT start the build.

Decisions (Gene, 12/07, via AskUserQuestion):
- Wizard host = **Speedy** ("Aisey" in the note meant Speedy). Speedy tier **v1**.
- Wizard = **generate + run**: the C# port builds the pack for the chosen release, size and options (Connect: list of providers; CRUD: with or without business rules, stewardship duration; and so on), then starts the run and shows status.
- Targets = **lab pairs only**. A lab pair may be used only AFTER everything needed to run today's packs as they are has been backed up and saved.
- Python generators **retire after parity**: C# becomes the only source, with golden-file parity tests against today's generated packs.
- Build hold = release the goal's tasks but **leave the group inactive**, so no builder claims them.

Gene 12/07 21:58-22:00 (second round): order = save the 9 missing lab backups FIRST, then tasks 1-5. New lab backups go to E:\LabSeeds (D: full). Docs = all four surfaces (CrewChief Packs help 60-77 + 81, TestAuto Lab_01-07, Lucid lab diagram, published summary page). Wizard "all 3" = parallel, each pack on its own lab pair, statuses side by side. Earlier decisions confirmed unchanged.

Progress 12/07 22:50: task 1 DONE (help commit speed-merchants 2f0f2f36 unpushed; Lucid lab doc pages 3+5 updated; summary artifact https://claude.ai/artifact/7TxE9keDeHu2JeaVhwFpTn slug 345a3465-17e7-4892-a751-2b19ca77ecbd, republish with final save state). Task 2 review running in a background agent and will write speedmerchants docs/planning/2026-12-07-pack-generator-port-review.md. Goal id G49 is free (G48 is the last).

Related: [[project_lab_multi_release_25r4_plan_2026-12-06]], [[project_test_server_linux_speedy_v1_2026-12-01]]

## Third round (Gene 2026-12-07 ~23:15 EST, AskUserQuestion)
- Generator port = BUILD-TIME tool in the Speedy repo (golden parity, then Python retires). Wizard only picks run values from shipped packs + launches; new provider/size/release = regenerate + ship.
- Surface = BOTH in v1: web wizard page AND chat entry ("start a new standard matching run").
- REQ-TPL-029 amend: add BusinessRules + Iterations (CRUD) and Threads (Connect) as run values.
- Move gen_matching*, matching_parts, gen_crud (from ai-setup work/crud-sql-source bbb213b, the byte-exact one), gen_install into speed-merchants CrewChief/packs/tools/generators first.
- Task 2 DONE: review doc speedmerchants docs/planning/2026-12-07-pack-generator-port-review.md, commit a9726dd7 (branch bug/speed_updates_2026_12_01/genewebb). Parity: every family regenerates byte-equal.
- Requirement conflicts to handle: FEAT-TEMPLATES-001 scope_out (generator not shipped) + REQ-TPL-029 run values (REVIEW, editable); FEAT-AI-AGENTS-001 is READY (do not edit; new target applies its contracts). DOMAIN PACKRUN unused.

## Status 2026-12-07 23:50 EST: tasks 1-5 DONE (build NOT started)
- Task 3: G49 "Pack-run wizard and C# pack generators (v1)" on board, released + FROZEN (config.json focus.frozen, backup config.json.bak-20261207-g49). Session id used: plan-g49a7c21.
- Task 4: FEAT-PACKRUN-WIZARD-001 (NEW, REQ-PACKRUN-001..015) + FEAT-PACKGEN-PORT-001 (PORT, REQ-PACKGEN-001..007, Q-PACKGEN-001 open: port lint/catalog or pwsh) DRAFT; FEAT-TEMPLATES-001 got Q-TPL-005 (run values) + Q-TPL-006 (28 donor lab workloads vs 10 in REQ-TPL-031) ANSWERED_PENDING_APPLICATION. Commit 68537787. Validator: no new errors (35 pre-existing).
- Task 5: docs/planning/2026-12-07-pack-run-wizard-build-plan.md (fadd9a83), 23 rows G49.T002-T036 + T099. Pushed.
- Next for Gene: P1 move generators into speed-merchants, answer Q-PACKGEN-001, clean-session review, approve, unfreeze G49.

**12/08 ~09:30 round 4 (owner chose "Add both"):** REQ-PACKRUN-016..018 (both-sides release check + repair = move SQL to app container's release; keep existing save file as .prev-<yyyyMMdd-HHmm>; step time limits + leftover process refusal). New DRAFT FEAT-LAB-UPKEEP-001 (nightly upkeep: OS, SQL image same line, Speedy parts, twins via SQL switch, off-lab copy SHA both sides; TestAuto/CrewChief out of scope - owner: interim scripts until Speedy, then they go away) and FEAT-SCHEDULER-001 (server-held schedules for ANY run kind; owner asked for it; Speedy had none, FEAT-STEP-SCHEDULE-TASK-001 scopes it out). Commits 4c3ab614 (owner answers in build plan sec 6) + d878f2df, pushed. No board rows yet for the two new features; cut after review/approval.

**12/08 ~09:45 round 5 (Gene: "Port both now", "Here, now, together", then "integrate this into the streams goals and requirements and update the status page"):**
- Q-PACKGEN-001 = port lint + catalog to C# (REQ-PACKGEN-008/009, AC-007/008), Q-TPL-005 applied (8a1ac018). Q-TPL-006 applied (dea12d81 + ccbd8747): Gene chose ALL 28 donor lab workloads at 9d086154 (harness + monitor too), EVERY step inline (REQ-TPL-031 umbrella + REQ-TPL-036..040 per folder + REQ-TPL-041 common-admin-group-set, AC-TPL-023 rewritten, AC-TPL-032), per-release values in wizard-<Set>.
- Naming rule kept from G48.T026 defaults: Speedy sets are lab-<name> (12 incl. lab-image-tags, lab-capabilities); the 4 wizard-run workloads keep REQ-CWIZ-008 names attach-to-start-point, pair-build, dataset-run, reset.
- Lesson: before editing a requirement YAML on main, check open rows whose writeSet/patch owns it (G48.T070 + G45.T024 built patches own CWIZ + UI-SHELL) -> CWIZ change became row G49.T025 with prepared diff .streams/plans/G49.cwiz-release-entries.diff; code row G49.T026.
- Board: G50 "Server-held scheduler and lab upkeep (v1)" released + FROZEN (11 rows, plan docs/planning/2026-12-08-scheduler-lab-upkeep-build-plan.md, config backup config.json.bak-20261208-g50); G49 +T021 lint port, +T022 catalog port, +T025/T026; T002/T003 retired; G48.T026 BLOCKED until G49.T005 approval + step rows.

**12/08 ~10:20 round 6 (integration finished):**
- Step features: FEAT-STEP-PROXMOX-001 (REQ-PROXMOX-021..023 RegisterName/UnregisterName, rev fd72985d) and FEAT-STEP-CONTAINER-001 (REQ-CONTAINER-030..036 SaveBackup, Login by sid, databaseOptions, RestoreDatabase read-back, token-resolved action, active-project file; rev 2b300c8a, status READY->REVIEW, old approvals stale). Gene committed the agent's edits as b9a4c7ab "updates"; ids + views 70ab2366.
- Owner answer: active-project file + compose folders under $HOME/speedy everywhere (donor uses $HOME/crewchief); REQ-TPL-031/AC-TPL-023 rewrite the path (58adf3f5); TEMPLATES now a57d7e36, PACKRUN-WIZARD + LAB-UPKEEP re-pinned.
- Board: G49.T023 (Proxmox names) + G49.T024 (container actions) added, both after G49.T005; G48.T026 waits on both, still BLOCKED; G49.T005 gate title covers the 7 artifacts + CWIZ proposal, unfreeze G49 AND G50 after approval.
- Kit gotcha: Revise-Task addDependsOn on a blocked row releases it to planned; include "release":"block" + note in the same batch (lesson added).
- Clean-session review prompt delivered to Gene (scratchpad review-prompt.md). Open author point: donor project pattern refuses `sqlA` used by ~15 approved container criteria.
