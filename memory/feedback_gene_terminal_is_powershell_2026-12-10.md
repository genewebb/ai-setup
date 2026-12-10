---
name: feedback-gene-terminal-is-powershell
description: "Gene always works in a PowerShell terminal; never hand him bash samples. The ! prefix runs bash here, so wrap PowerShell for it."
metadata:
  node_type: memory
  type: feedback
  originSessionId: 3b57d660-f623-4d88-9f15-d67a6cbf3dba
  modified: 2026-12-10T16:46:14.791Z
---

Gene always works in a PowerShell terminal (pwsh 7). Every command I give him to run must be PowerShell, never bash
(no `export`, `$(...)` bash forms, `&&` chains written for bash, `/c/...` paths, or `sudo`/`grep` on Windows).

The `!` prefix in Claude Code runs Git Bash, not PowerShell. A PowerShell line pasted after `!` fails with a bash syntax
error (12/10: `syntax error near unexpected token '('` on a Register-ScheduledTask line). For a `!` command:
- write the PowerShell to a .ps1 file and give `! pwsh -NoProfile -File C:/path/script.ps1`, or
- for one short line, `! pwsh -NoProfile -Command "<line>"` (watch the quoting).
Otherwise give the plain PowerShell command for him to paste into his own PowerShell window.

**Why:** Gene, 2026-12-10: "you are always running in a powershell terminal not bash so you stop giving me bash samples",
after a bash-wrapped sample of mine failed.

**How to apply:** Before every command shown to Gene, check that it is PowerShell. Commands for Linux lab VMs still run
inside `ssh ... "sudo qm guest exec ..."` from PowerShell. Related: [[feedback-voice-caveman-plus-truth-format]].
