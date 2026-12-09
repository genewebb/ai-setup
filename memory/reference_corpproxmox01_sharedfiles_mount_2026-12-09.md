---
name: reference-corpproxmox01-sharedfiles-mount
description: "CorpProxMox01 mounts the Azure Files share (S: drive, smshareddrive/sharedfiles) at /mnt/sharedfiles via fstab since 2026-12-09"
metadata:
  node_type: memory
  type: reference
  originSessionId: 4946bac9-ff53-4537-a126-6d8d175f067f
  modified: 2026-12-09T13:59:41.136Z
---

On 2026-12-09, CorpProxMox01 got a CIFS mount of the same Azure Files share that `C:\PowershellScripts\mapdrive.ps1` maps as S: on Windows (`//smshareddrive.file.core.windows.net/sharedfiles`).

- Mount point: `/mnt/sharedfiles` (holds ISOs, DBBackups, Containers, Deploy, Licenses and the other S: folders).
- Credentials: `/etc/smbcredentials/smshareddrive.cred` (mode 600, username=smshareddrive, password = the account key from mapdrive.ps1).
- fstab options: vers=3.1.1, serverino, nosharesock, actimeo=30, dir_mode/file_mode 0777, _netdev, nofail.
- Outbound TCP 445 from the host to Azure is open.
- Access path used: from SMVMTR1, `ssh -i C:/ProgramData/TestAutoIsolation/ssh/corpproxmox01_tai_ed25519 speedmerchants@10.36.53.176` (passwordless sudo). The auto-mode check blocks Claude from running this ssh command, so Gene runs it with `!`. In Bash, use forward slashes in the key path.
- Not added as Proxmox `pvesm` storage. Proxmox storage expects `template/iso/` under the share root, so it would not list the share's `ISOs` folder as ISO storage.

Related: [[project-corpsql03-proxmox-conversion]], [[feedback-ws2025-eval-iso-latest]].
