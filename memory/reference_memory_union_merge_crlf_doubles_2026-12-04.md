---
name: reference_memory_union_merge_crlf_doubles_2026-12-04
description: "ai-setup memory/ is stored LF (memory/** text eol=lf, main d523902, 12/04) so union merges of MEMORY.md/index_*.md no longer double; prof merges use -X renormalize; repo-wide normalization handed to SMVMTR1 planner (D:\\Laptop\\line-endings\\proposal.md L1-L4)"
metadata:
  node_type: memory
  type: reference
  originSessionId: cfb476ae-bc20-4aef-98c6-34a70da6794d
  modified: 2026-12-04T23:42:01.303Z
---

**Problem (seen 589fb06, 24d30e9):** `memory/MEMORY.md` and `memory/index_*.md` merge by union (`merge=union`), and the repo is byte-for-byte (`* -text`). A CRLF copy against an LF copy differs on every line, so the union kept BOTH whole files.

**Fix (Gene 12/04, main d523902):**
- `.gitattributes`: `memory/** text eol=lf`. Git stores memory LF whatever wrote it, so the writer's line endings no longer matter.
- memory/ was renormalized. `feedback_grader_clause_shapes_that_fail.md` had literal backspace/CR bytes; they were replaced with escape text.
- `prof git pullthenpush` (GitGroup.ps1) and the hub merge (Sync.ps1) run `merge -X renormalize`. `Set-GeneTargetGitConfig` sets `merge.renormalize=true`. The laptop clone has it set too.
- Tests in setup/tests/Prof.Tests.ps1 cover an old CRLF copy merging with the normalized one, and a CRLF write after normalization.

**Still open:** clones bootstrapped before the fix (SMVMTR1, SMVMTR2) lack `merge.renormalize`. Use pullthenpush or set it by hand. Repo-wide normalization (.sh/.md/json/ps1) was given to the SMVMTR1 planner as `D:\Laptop\line-endings\proposal.md` (L1-L4, L1 = find which kit files must stay byte-for-byte). Gene wants it filed as a work item, not done ad hoc.

Check after a merge: `grep -c "^Index of memories" memory/MEMORY.md` must be 1.
See [[project_ai_setup_branch_workflow_2026-10-18]], [[feedback_kit_proposals_via_planner]], [[reference-smvmtr1-staging-d-laptop]].
