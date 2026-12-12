---
name: feedback-speedy-work-on-stream-host-branch-2026-12-11
description: "Speedy (speedmerchants) work is done on SMVMTR1 on the branch Gene names, never authored on the laptop clone or on a new branch"
metadata:
  node_type: memory
  type: feedback
  originSessionId: bdf2be7c-5255-49e7-b4c4-60f101a318c9
  modified: 2026-12-12T01:07:04.998Z
---

Gene, 2026-12-11, during the decision-record cleanup plan: "all work should be done on SMVMTR1 not on my local laptop" and "You were told to do all work in origin/bug/speedy_updates_20261208/genewebb so put it all there". He also had me delete the extra work branch I had cut on the laptop.

**Why:** the stream kit runs on SMVMTR1 and that is where the Speedy branch lives and is worked; a laptop commit on a side branch is invisible to him there ("I do not see any work to commit on either"). git-guard also blocks Claude pushing speedmerchants from the laptop (Push = no), so laptop commits cannot reach SMVMTR1 without Gene.

**How to apply:** for speedmerchants changes, do not cut a new branch and do not author on the laptop clone. Use the branch Gene names (on 2026-12-11: `bug/speedy_updates_20261208/genewebb`). From a laptop session, limit work to read-only analysis and stage documents, patches and a continuation prompt in `\\SMVMTR1\d$\Laptop` (see [[reference_smvmtr1_staging_d_laptop]]); the work itself runs in a session on SMVMTR1. My interpretation: asking "which base branch" was the wrong question; the right check is "which machine and which existing branch".
