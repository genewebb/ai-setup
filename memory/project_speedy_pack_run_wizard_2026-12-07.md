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

Related: [[project_lab_multi_release_25r4_plan_2026-12-06]], [[project_test_server_linux_speedy_v1_2026-12-01]]
