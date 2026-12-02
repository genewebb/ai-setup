---
name: project-speedy-owner-answers-2026-11-29-gates-stepsearch
description: "Gene's 2026-11-29 late answers - Speedy lab gates scheduling (G15.G08 on CorpProxMox01, later), step-search and perf-cost rulings"
metadata:
  node_type: memory
  type: project
  originSessionId: f21c7427-c93f-4602-92a1-0ef13abca47d
  modified: 2026-11-30T18:02:55.007Z
---

Gene answered these at 23:19 to 23:30 EST on 2026-11-29, in a stream-plan session on SMVMTR1.

**Lab gates:**
- G12.G01, G15.G10 and G15.G12: "Okay schedule". Run each when needed. Each gate stays open until its evidence is recorded.
- G15.G08 (live fleet proofs): run it later, on the new CorpProxMox01 lab. See [[project-corpsql03-proxmox-conversion-2026-11-09]].

**Decision gates:**
- G15.G06: No. The old CLI ramp stderr lines do not come back.
- G15.G07: "No wraps, fix this". The 768 px badge must not wrap; the fix is an ellipsis plus a tooltip.
- G15.G11: superseded 2026-11-30. Gene's 11-29 answer limited AC-FLEETCHAN-017 to before cutover, but on 11-30 Gene chose "Keep withdrawn": the 2026-10-27 ruling that removed the direct-SQL worker mode stands, AC-FLEETCHAN-017 stays withdrawn, and the gate is moot.

**Step search and perf cost (applied to rows G44.T006 and G44.T007):**
- Fleet-safe is a per-step-type flag. For the first cut, the flagged types are REST Get, Search, Create and Update, and CDP Get, Create and Update.
- A Shuffle runs every child once per pass, in a random order. It is a new flow node kind.
- A Search step needs nothing from an earlier step. It produces the record codes it found.
- Concurrent load operations run on dedicated isolated VMs. Each one takes the load it used on its own VMs, measured the way TestAuto does today.

**Why:** these answers close the G44 step-search questions and decide where the lab proofs run.

**How to apply:** do not ask Gene these again. Schedule G15.G08 on CorpProxMox01 when the fleet proof work comes up.
