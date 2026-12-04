---
name: project_scorecard_page_export_2026-12-03
description: "Scorecard page-level Copy/Save (one sheet of all charts) approved 12/03 for CRUD, Connect, Matching; defaults all ticked"
metadata:
  node_type: memory
  type: project
  originSessionId: 5cd75673-9d2b-457a-b45b-756b873ec375
  modified: 2026-12-03T23:55:37.326Z
---

12/03 Gene approved mockup https://claude.ai/artifact/MnmZSC8xRcPbVjcmCZK7or: a page bar next to Expand all
(Include menu, Copy page, PNG/JPG/PDF, Save page) paints every picked chart card of the open tab onto one sheet.
Header = title + sub line, tab chips on the right (like Gene's sample screenshot); footer = baseline, executions, store, time.

- Default: EVERY card ticked (closed cards opened for the paint, then restored); user unticks to leave out.
- Matching Latency: all operation cards on ONE sheet. Width = page width.
- Per-card Copy/Save stay. Same day: CRUD/Connect Show "This tab" renamed "Default".

Status 12/03: BUILT, uncommitted, not checked in the real app yet. PageExportBar + PageSheet (Components/VersionCompare),
<Page>.PageSheet.cs per scorecard, vcChart.copyPage/exportPageImage/exportPagePdf. Cards carry data-vc-card-key;
ChartCardState lists cards + ticks. Empty states (.vc-empty) paint as text; canvas >16000px drops to scale 1, then refuses.

**Why:** one pasteable image per tab for decks/Teams. **How to apply:** builds on vcChart render() in
TestAuto.Web/wwwroot/js/chart-export.js. Related [[project_scorecard_run_time_view_2026-12-03]].
