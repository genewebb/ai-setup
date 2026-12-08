---
name: reference_lab_vs_iaas_hardware_2026-12-06
description: "Lab pair VMs are 16 vCPU (8 physical EPYC 9474F cores + SMT, pinned) with 160 GB SQL / 128 GB app; IaaS SMVM2/SMVMDB2 are 32 logical (16 cores) Xeon 8370C with 256 GB each"
metadata:
  node_type: memory
  type: reference
  originSessionId: a2bceaca-a5a0-452d-a618-d4a589e37498
  modified: 2026-12-06T18:15:20.810Z
---

Checked 12/06/2026 (Gene thought the lab was 24 core / 256 GB; it is not).

- CorpProxMox01 lab pairs (qm config 9411/9412, 9421/9422, 9431/9432): every SQL and app VM has cores=16, sockets=1, cpu=host, numa=1, balloon=0. Each is pinned (affinity) to 8 physical cores plus their SMT siblings (e.g. crud-sql 50-57,146-153). SQL VMs 163840 MB (160 GB), app VMs 131072 MB (128 GB). Host: 2 x AMD EPYC 9474F 48-core, 4 NUMA nodes, 1.5 TB RAM.
- IaaS SMVM2 and SMVMDB2 (Win32 CIM): 32 logical processors = 16 cores x 2 threads, 1 socket, Intel Xeon Platinum 8370C @ 2.80 GHz, 256 GB each.
- TestAuto metric rows carry matching labels: lab APP16CORE128GB / SQL-OP16CORE160GB, IaaS APP32CORE256GB / SQL-OP32CORE256GB (executionAppCores 16 vs 32).

So IaaS has 2x the threads and physical cores and 2x / 1.6x the memory; the lab has much faster cores. Use this when comparing lab and IaaS throughput. Related: [[project_lab_prometheus_and_three_pack_test_2026-12-03]]
