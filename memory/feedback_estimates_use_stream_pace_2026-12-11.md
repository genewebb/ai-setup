---
name: feedback-estimates-use-stream-pace-2026-12-11
description: Time estimates for stream-kit work must use measured stream throughput, not serial human pace; my day/week guesses ran far too long
metadata:
  type: feedback
---

Gene, 2026-12-11, after I estimated 2 to 3 days for a requirements cleanup and 1 to 2 weeks for 11 kit changes: "your estimates are horrible what you say takes days takes hours and what you say takes weeks take less than a day in my experience." The stream host has 32 logical cores and 256 GB, and he runs many rows in parallel.

**Why:** I estimated as if one agent worked the items one after another. The board itself showed about 643 builder returns in 30 days (roughly 21 a day) with the stream nearly done on a large product.

**How to apply:** when asked how long stream work takes, derive it from board data (rows or returns per day, parallel lanes available) and say so; give hours, not days, unless the data says otherwise. If no throughput data is at hand, say "I do not know" and offer to read the board rather than guessing. Do not use a long estimate as a reason to cut scope. Related: [[feedback-speedy-work-on-stream-host-branch-2026-12-11]].
