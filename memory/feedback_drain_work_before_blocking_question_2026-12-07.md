---
name: feedback-drain-work-before-blocking-question
description: "Lab runs: before an AskUserQuestion that blocks the session, start or finish every independent piece of running work; never leave failures and finished chains idle behind a pending question (2.5 h stall 12/07)"
metadata:
  type: feedback
---

2026-12-07: I asked Gene the CRUD-base question at 05:48 while connect-base-create had just failed and the matching22 chain was finishing; the question blocked until 08:29, so the failure and the next matching steps sat idle 2.5 hours (Gene was away overnight).

**Why:** AskUserQuestion stops the session until Gene answers; he may be away for hours. Same root as [[feedback-no-stale-waits-check-liveness]].
**How to apply:** before asking, diagnose and fix or restart every failed/finished background item, start every next step that does not depend on the answer, then ask. If Gene is likely away, put the question in the 30-minute status text and keep working on independent items; ask with the tool only when nothing else can move.
