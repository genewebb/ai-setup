---
name: project_memory_stores_retired_2026-12-10
description: "2026-12-10 Gene retired 3 dead memory stores (MCP knowledge graph, Qdrant work/code indexes, Obsidian vault 03 Shared\\Memory) for Claude Code, Copilot and OpenCode; file auto-memory is the only store; MEMORY.md Active work moved to index_active_work.md"
metadata:
  type: project
---

**Decision (Gene, 2026-12-10):** file auto-memory (`~/.claude/memory`, junction to `C:\devops\repos\ai-setup\memory`) is the only memory store. Retired, data left on disk:
- MCP knowledge graph (`%USERPROFILE%\ai\memory\memory.jsonl`, last written 2026-09-22): server removed from `claude\mcp-servers.json`, VS Code `%APPDATA%\Code\User\mcp.json`, `~\.config\opencode\opencode.json` (backups `*.bak-2026-12-10-retire-memory` beside the last two).
- Qdrant `qdrant-work` / `qdrant-code` (proxy on port 7020 gone, no container): allow rules removed from `claude\permissions.yaml`.
- Obsidian vault memory `{VaultWorkRoot}\03 Shared\Memory` (17 files, last written 2026-08-01): section removed from `claude\CLAUDE.md`; the `00 Credentials` never-read rule stays.
- Startup step "Evaluate skill promotion" (counted graph entity observations) removed; the `skill-promotion` skill itself is still installed.

**Evidence (60 days, 170 laptop sessions):** graph read in 9 sessions, written in 0; Qdrant 0 calls; vault memory touched by 1 session; auto-memory written by 43 sessions (188 files in 30 days).

**Not changed:** `C:\Users\agenewe\AI\AGENTS.md` (other repo, edit-denied for Claude; VS Code Copilot still loads it and it still names the graph and Qdrant tools). Obsidian MCP (Local REST API, port 27124) stays; it only connects when Obsidian is already running at session start.

**MEMORY.md trim:** "Active work" list moved to [[index_active_work]] (file `index_active_work.md`); MEMORY.md went 17.3 KB to about 8 KB. New active-work lines go in that index, not MEMORY.md.

**Why:** instructions made every session check stores nothing had written to for months: wasted calls, stale facts. Measured laptop startup context was about 80K tokens before the first reply.
**How to apply:** never propose the graph, Qdrant or vault memory as a store; if semantic search is wanted later, it is a new decision. See [[project_obsidian_memory_system]], [[project_remember_plugin_install]].
