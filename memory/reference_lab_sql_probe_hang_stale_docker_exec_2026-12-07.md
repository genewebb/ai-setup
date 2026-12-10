---
name: reference-lab-sql-probe-hang-stale-docker-exec
description: "Lab SQL release swap hangs 900 s: docker exec sqlcmd prints 1 but never exits while a stale docker exec (hours old) is attached to the same container; kill the stale exec"
metadata:
  type: reference
---

2026-12-07 22:51: lab-release-switch crud22 25r4->26r1 timed out at "Swap The SQL Servers" (900 s). On the crud SQL VM (172.16.10.221) the 26r1 container was up and recovered, but the health probe `docker exec ... sqlcmd ... SELECT 1` printed `1` and never exited (timeout exit 124). A `docker exec -u 0 <ctr> cat ...26R1_ready.bak` from 9.5 h earlier was still attached to the same container id.

Fix that worked: `sudo kill` the stale exec client plus the hung probe and swap script, kill the local orphaned ssh proxy (it held the lab runner pipe open, so labrun never printed RESULT), then re-probe: exit 0.

After a half-done swap, the SQL VM `.active` already names the new release while the app VM still runs the old one, and the switch precheck refuses ("the active SQL release is X, not Y"). Resume with lab-app-vm-stop, lab-release-sql-switch back to the old release, lab-app-vm-start, then the switch again.

**How to apply:** before a swap or save chain, `ps -eo pid,etime,cmd | grep "docker exec"` on each SQL VM and kill any exec older than the current run. See [[project-lab-multi-release-25r4-plan]].

**Recovery after a lab-release-switch that fails partway (12/08 00:10):** the switch runs Stop Profisee, Swap The Profisee Containers (step 4), then Swap The SQL Servers (step 5). A hang at step 5 leaves the APP VM already on the new release (the container named `profisee` is the new one, the old one is renamed `profisee-<old>`), while SQL `.active` may also be on the new release. Before any revert, check BOTH sides: `docker ps -a` + `docker inspect` image digest on the app VM, and `cat /home/tester/crewchief/profisee-sql.active` on the SQL VM. On 12/07 I reverted only SQL to the old release; the app stayed on the new one and WaitHealthy timed out after 30 min (exit 5). Fix = put SQL on the release the app container runs, then vm-start and continue from the save.

**Twin start needs its release on the shared SQL VM (12/08 07:42):** lab-app-vm-start Pair=<pair>22 waits for health, so the twin's release (25r4 for all twins after the 12/07 saves) must be the active SQL release first: lab-app-vm-stop <pair>, lab-release-sql-switch <pair> From=26r2 To=25r4, lab-app-vm-start <pair>22, and the reverse to go back. My OS-update script skipped the SQL switch and started connect22's 25r4 container against SQL 26r2; caught after about 1 min, container stopped by hand (no health reached). Any maintenance that boots a twin follows this order.
