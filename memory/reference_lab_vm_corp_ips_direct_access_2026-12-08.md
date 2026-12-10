---
name: reference_lab_vm_corp_ips_direct_access_2026-12-08
description: "Stable access 12/08: corpproxmox01:<port> forwards lab-access-fwd-* (RDP 339xx, ssh 229xx, SQL 144xx); VMs also have a corp DHCP NIC (vmbr0) reachable directly: RDP 3389 on app/harness, ssh tester (key) + SQL 1433 on SQL VMs; no host tunnel needed (host lab key is restrict'ed)"
metadata:
  node_type: memory
  type: reference
  originSessionId: a3afd16e-966a-4091-80f0-d9de65daa301
  modified: 2026-12-08T20:01:48.839Z
---

Checked 2026-12-08 from SMVMTR1. Every lab pair VM has net0 on vmbr0 (corp DHCP) plus net1 on vmbr1 (172.16.10.x private). The corp addresses are reachable directly, so RDP and SSH need NO gateway through CorpProxMox01.

Corp DHCP addresses on 12/08 (they can change; read with `qm guest cmd <vmid> network-get-interfaces` on the host):
- connect: SQL 9411 10.36.52.193, app 9412 10.36.52.21, harness 9413 10.36.52.7
- crud: SQL 9421 10.36.53.93, app 9422 10.36.52.30, harness 9423 10.36.52.11
- matching: SQL 9431 10.36.53.104, app 9432 10.36.52.36, harness 9433 10.36.52.13
- Twins 9414/9424/9434 were stopped; their corp addresses were not read.

Access:
- Windows VMs: RDP 3389 is open. Account is local Administrator. For WS2025 the password is believed to be Local Secret CorpProxMox01Profisee:WindowsAdminPassword (not verified for the clones). For the WS2022 twins it is /root/ws2022src/admin.txt on the host.
- SQL VMs: ssh `tester` with the lab key, which works without restriction on the VMs. Password sign-in is off.
- SQL containers: 1433 on the VM corp address, profisee-sql-<release>-sql-1, login sa.
- Host 10.36.53.176: the speedmerchants key has `restrict,from="10.0.0.6"`, so ssh -L tunnels fail ("administratively prohibited"). root login with password is on. There is no genewe account on the host.
- Host forward 14433 goes to matching SQL 172.16.10.231:1433.

STABLE NAMES (Gene chose option A 12/08): forwards on the host, systemd units `lab-access-fwd-<port>.socket/.service` made by hand, not by the CrewChief pack. They go to fixed private addresses. RDP: 33912/33913 connect app/harness, 33922/33923 crud, 33932/33933 matching. ssh to the SQL VMs: 22911/22921/22931. SQL Server: 14411/14421/14431. All tested end to end (RDP X.224, TDS, ssh) 12/08 15:1x. Use `corpproxmox01.corp.profisee.com:<port>`.

Royal TS prompt for the laptop: D:\Tmp\Access.md. Related: [[reference_lab_vs_iaas_hardware_2026-12-06]] [[project_lab_names_signin_cert_2026-12-02]]

**Side SQL VMs (corp DHCP, checked 2026-12-09):** 9415 ModelSourceConnect 10.36.53.230; 9425 ModelSourceCRUD 10.36.52.10; 9435 ModelSourceMatching 10.36.52.128; 9416 ConnectExport 10.36.53.71. All use SQL on port 1433 with the lab sa login. These addresses are DHCP and can change; get the current one with `qm guest cmd <vm> network-get-interfaces`.
