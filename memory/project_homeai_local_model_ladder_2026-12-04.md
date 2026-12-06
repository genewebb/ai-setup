---
name: project_homeai_local_model_ladder_2026-12-04
description: "HomeAI local LLM ladder 12/04 result: Qwen3.6-35B-A3B UD-Q4_K_M wins (20/20, 17 tok/s); dense models too slow; needs docker-host off"
metadata:
  node_type: memory
  type: project
  originSessionId: c9a4ad99-de1f-4638-b186-8baff7d012de
  modified: 2026-12-06T02:10:01.670Z
---

2026-12-04 model ladder on HomeAI (890M iGPU, 32 GB) through OpenCode, results in Q:\Work\Work\99 Documentation\homeai\HomeAI - Local Model Ladder.md.

- Winner: Qwen3.6-35B-A3B unsloth UD-Q4_K_M (22.1 GB): 12/12 base + 8/8 hard tasks, ~17-18 tok/s gen, cold 12K prompt 25 s, warm 0.1 s, median OpenCode task 125-167 s.
- Runner-up R2 = same model Q3_K_M: 19/20, slower. R0 Qwen4-35B-A3B IQ2_XXS: fails (2-bit garbage). Dense Qwen3.8-27B 3.4 tok/s and Qwen3-14B 5.9 tok/s fail speed gate.
- Constraint: winner needs ~23 GB GPU memory, so docker-host (8 GB) cannot run alongside; the BIOS UMA change does not help (it removes the 4 GB carve-out the model uses). R2 (Q3_K_M) DOES run with docker-host + SQL up (tested, 4.7 GB host free, same speed, T04 retest 2/3). Gene decides (Work To Do 14).
- 12/05 thinking-off (`--reasoning off`): same model 18/20, median 16.5 s basic / 71 s hard (vs 125/167 s on). Thinking text was ~1,900 tokens per simple task = the whole delay. Gene called the thinking-on speed impractical.
- 12/05 C# test (csharp_tasks.py C01-C08, dotnet test + hidden tests, 2 runs): Qwen3.6 Q4 think-off 16/16 median 75 s = C# winner; think-on 16/16 182 s; Qwen3-Coder-30B UD-Q4_K_XL 13/16 170 s (more calls). Qwen3-Coder-Next too big. .NET 10 SDK in CT 150 needs XDG_RUNTIME_DIR set under pct exec.
- Not done: CT 150 router reservation, model server autostart (systemd + onboot).

**Why:** Gene wants the best speed/accuracy local model for OpenCode on the home box.
**How to apply:** start from this winner; retest only if new Qwen MoE ~3B-active models fit under ~24 GB.

Related: [[reference_homeai_gpu_ttm_boot_refresh_2026-12-04]]
