---
name: reference_homeai_gpu_ttm_boot_refresh_2026-12-04
description: "HomeAI (GMKtec EVO-X1, 890M iGPU) GPU memory cap; /etc/kernel/cmdline edits need proxmox-boot-tool refresh + reboot; local LLM bench in CT 150"
metadata:
  node_type: memory
  type: reference
  originSessionId: c9a4ad99-de1f-4638-b186-8baff7d012de
  modified: 2026-12-05T00:05:49.804Z
---

HomeAI Proxmox host 192.168.8.210 boots via proxmox-boot-tool (ZFS, UEFI). Editing /etc/kernel/cmdline does NOTHING until `proxmox-boot-tool refresh` + reboot. Check `/proc/cmdline`, not the file.

- 2026-12-04: ttm.pages_limit=6291456 sat in the file since Oct but never applied, so amdgpu GTT stayed at the default half of RAM (14.5 GB). Probably why the Oct local-AI test (qwen3-coder 30B, 1.6 tok/s) was slow. After refresh+reboot: GTT 25.8 GB, Vulkan reports 28672 MiB.
- Verify: `cat /sys/class/drm/card0/device/mem_info_gtt_total` (and `/sys/module/ttm/parameters/pages_limit`).
- Out-of-GPU-memory shows as `vk::DeviceLostError` in llama.cpp + dmesg "Not enough memory for command submission". 64K ctx KV at f16 is big; use `-ctk q8_0 -ctv q8_0`.
- Local LLM bench lives in CT 150 `llm` (192.168.8.216, DHCP): llama.cpp Vulkan b13000 at /opt/llama/cur, models in /models, scripts in /root/bench (serve.sh, ladder.sh, llm_speed.py, agent_suite.py run through OpenCode 1.19.6 `opencode run -m llama/bench --auto`). Script sources: Q:\Work\Work\99 Documentation\homeai\HomeAI - Bench.
- Gene chose OpenCode (not Hermes) as the agent for HomeAI, 2026-12-04.

Related: [[project_homeai_local_model_ladder_2026-12-04]]
