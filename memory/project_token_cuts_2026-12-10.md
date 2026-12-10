---
name: project-token-cuts-2026-12-10
description: Token-cut decisions of 12/10 in ai-setup settings template: 200K compact window, plugins off, claude.ai connectors blocked, skills left on, broad-search delegation
metadata:
  type: project
---

Token cuts decided by Gene on 2026-12-10, held in `claude\settings.template.json` (ai-setup main), installed on the laptop the same day.

- Auto-compact at 200K on both machines: env `CLAUDE_CODE_AUTO_COMPACT_WINDOW=200000` (the env var outranks the per-model "auto" setting; the plain `autoCompactWindow` key does not).
- `pluginsOff` (new template key, forced off on every install): claude-code-setup, frontend-design, code-simplifier, claude-md-management, skill-creator, context7, feature-dev, watch, remember. remember's hook and script are removed.
- `props.deniedMcpServers` (new owned `props` block): 44 unused claude.ai connectors. Verified on the laptop: Claude Code lists them as blocked by policy. Kept on: Lucid (Gene: "Leave the Lucid connector active"), Claude Docs, Claude Data, Meetings.
- Skills: ALL left on (Gene: "leave all the skills on for now"). A name-only list of 145 skills was built and removed; do not re-add it without asking.
- CLAUDE.md Delegation: broad searches go to a read-only `Explore` subagent; everything else stays in the main loop.
- TokenEconomizer `toolprune=propose` for the ai-setup repo.
- superpowers stays on (the stream box uses it).

**Why:** measured cost is long sessions (200-260K tokens per turn, compaction near 367K), ahead of the 78-80K startup prefix. Laptop 60 days and stream box 7 days of transcripts.

**How to apply:** change these only in the template, then `prof setup reload`. On SMVMTR1 Claude and the streams run under the `speedmerchants` profile (`C:\Users\speedmerchants\.claude`), not genewe or agenewe: measure and install there. Related: [[project-memory-stores-retired-2026-12-10]].
