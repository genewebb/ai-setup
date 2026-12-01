---
name: project-competitive-perf-framing-2026-11-23
description: "Sales competitive perf analysis (Ben Bourgeois v1 docx): framing = TCO per TPS (SaaS vs SaaS), data-request inventory doc, stewardship ~1 req/s at any user label"
metadata:
  node_type: memory
  type: project
  originSessionId: 458270fa-5a7c-40cd-a3f9-a526ab59134b
  modified: 2026-11-24T01:38:55.270Z
---

2026-11-23: Gene reviewed `Q:\Work\Work\99 Documentation\PerformanceTestData\SalesAndMarketing\Profisee-Competitive-Performance-Analysis_v1.docx` (Sales, non-technical author). Output: `Profisee-Competitive-Performance-DataRequests.md` in the same folder (Q: is unmapped in an elevated shell; use `\\SynologyDS918\obsidian\...`).

Framing Gene chose: no raw speed numbers (avg, P50/P95, TPS, users) compare across vendors when the competitor's hardware is undisclosed. Compare **total cost (software + hardware/hosting, or subscription) over 3 years ÷ sustained TPS**. Preferred basis: Profisee SaaS on Azure vs competitor SaaS (subscription vs subscription). Competitor prices only from sourced Sales deal quotes.

Finding: stewardship CRUD runs send about 1 req/s in total at the 1, 10 and 100 user labels (raw `data.tRecordInteractiveApiExecution`, 187 runs since 2026-09-01). The label is `ScenarioRuntime.MaxHangfireScenarioServersCount`. Root cause not yet verified in code.

**Why:** Sales was about to compare a $22K single server with Reltio's autoscaled fleet.
**How to apply:** for any competitive perf work, start with the cost basis; flag user-count claims until [[project-competitive-perf-framing-2026-11-23]]'s request-rate issue is resolved.
