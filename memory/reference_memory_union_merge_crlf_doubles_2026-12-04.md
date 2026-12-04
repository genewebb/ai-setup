---
name: reference_memory_union_merge_crlf_doubles_2026-12-04
description: "ai-setup MEMORY.md / index_*.md use merge=union; if one side is CRLF and the other LF, every line differs and the merge stacks both whole files. Fix = dedupe to one copy + the real new lines. prof git pullthenpush added 12/04."
metadata:
  node_type: memory
  type: reference
  originSessionId: cfb476ae-bc20-4aef-98c6-34a70da6794d
  modified: 2026-12-04T22:38:26.726Z
---

`.gitattributes` in ai-setup: `* -text` (no line-ending conversion) and `memory/MEMORY.md merge=union`, `memory/index_*.md merge=union`.
When a machine writes MEMORY.md with CRLF and another with LF, a union merge sees every line as changed and keeps BOTH full copies (index header appears twice). Seen 12/04 (origin CRLF, laptop LF) and earlier (commit 589fb06).

Fix: `git show ORIG_HEAD:memory/MEMORY.md` vs `git show origin/main:...`, diff with `tr -d '\r'`, keep one copy + the lines only the other side has, commit "memory: fix MEMORY.md duplicated by union merge".
Check after any merge: `grep -c "^Index of memories" memory/MEMORY.md` must be 1.

Related: `prof git pullthenpush` (GitGroup.ps1, 12/04) commits, merges @{u}, pushes; conflict opens VS Code; rerun finishes. Union files never conflict, so this doubling is silent there. Root fix (normalize memory line endings) not done. See [[project_ai_setup_branch_workflow_2026-10-18]], [[feedback_ai_setup_rollout_via_prof]].
