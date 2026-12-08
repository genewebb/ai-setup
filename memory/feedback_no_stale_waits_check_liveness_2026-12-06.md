---
name: feedback-no-stale-waits-check-liveness
description: "Gene 2026-12-06: never sit on a stale/dead background run (I waited 2 h on a dead Windows Update round); every wait loop checks the worker is alive, has a hard timeout, and I check background work at least every 30 min"
metadata:
  node_type: memory
  type: feedback
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-07T00:27:58.735Z
---

Gene 2026-12-06 19:25: "Do not wait two hours on stale runs anymore fix that issue".

What happened: the WS2022 source VM update loop polled only a state file. The reboot took longer than the fixed 90 s wait, round 2 started on the old boot, the reboot killed the task (LastTaskResult 0x41306), and the state file stayed "running". The loop waited from 17:12 to 19:20 on a dead worker.

**Why:** a state file written by the worker says nothing once the worker dies. Silence is not progress.
**How to apply:**
- Every poll loop checks liveness of the worker itself (scheduled task State, process, container, CrewChief run status), not only its output file. Dead for 3 checks = fail fast (retry once, then stop with a message).
- Every wait has a hard timeout sized to the job.
- Reboot waits compare LastBootUpTime before/after, never a fixed sleep plus "ssh answers".
- While background work runs, check it at least every 30 min (status cron 13,43) and report in the status. Related: [[feedback_always_make_long_runs_unattended]]
