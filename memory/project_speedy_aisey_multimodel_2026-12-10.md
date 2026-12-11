---
name: project-speedy-aisey-multimodel-2026-12-10
description: Speedy FEAT-AI-AGENTS-001 amended to Aisey 26R4 multi-model (owner decisions 12/10); proposal staged on SMVMTR1 D:\Laptop\aisey-multimodel for the planner
metadata:
  node_type: memory
  type: project
  originSessionId: 8df31fca-eac5-4514-a5c2-cb6cecb48554
  modified: 2026-12-10T20:21:59.132Z
---

On 2026-12-10, Gene asked for Speedy's agent requirements (FEAT-AI-AGENTS-001) to mirror Aisey 26R4 multi-model. That reverses the earlier "one model for all agents" decision of 12/05.

**Owner decisions, 2026-12-10:**
- Providers: all six in the Aisey catalog (OpenAI, AzureOpenAI, Anthropic, AzureAnthropic, BedrockAnthropic, Gemini).
- Eval gate: per model, shown in the picker. The router never delegates to an agent that has not passed on the chosen model.
- UI: "Keep the style of speedy but the layout of Aisey". The agents-page takes the Aisey full-screen layout; model admin takes the Aisey Models grid and side panel. Mockups are gated before any code.
- Route: through the planner.
- Q1: when a chosen model falls back to the default, show an inline notice. Aisey shows nothing, so this is a departure.
- Q2: use Aisey strings with "Aisey" replaced by "Speedy agents".
- Q3: credential is a Speedy secret only; no Key Vault.
- Q4: the administer role manages models.
- Q5: offer the catalog execution options (Effort etc.); never WebSearch.

**References:**
- Aisey reference re-pinned to chatbot `ae67bc1`. The only non-test change since `380f45ed` is the Bedrock provider.
- Aisey UI source: platform `b33c642eb4`.
- The agent framework (Microsoft.Agents.AI 1.20.0, Extensions.AI, ModelContextProtocol) is already required through the `aisey-reference-design` term and REQ-AIAGENT-001. Proposal P11 adds the versions and a check.

**Staged package:** `\\SMVMTR1\d$\Laptop\aisey-multimodel\`. It holds the proposal (P1-P12), the UI spec and the `source\` copies, so it needs no code repo. SMVMTR1's chatbot clone is stale (380f45e), and it has no platform clone.

**Why:** Aisey changed in the 26R4 prerelease, and Speedy reuses Aisey's stack and code.

**How to apply:** Gene gives the planner the short prompt. Then: FEAT goes to REVIEW, a clean-session review runs, Gene approves, mockups go through their gate, and the commit is made on SMVMTR1. Related: [[project-speedy-agent-verification-requirements-2026-11-22]].
