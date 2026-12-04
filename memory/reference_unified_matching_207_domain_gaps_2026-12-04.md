---
name: reference_unified_matching_207_domain_gaps_2026-12-04
description: "Matching metric writes get 207/8617 because written values are missing from PROD domain lists (RecordActionType, RecordSourceMode, ServerType); a 504 on the summary read failed 1M S2 12/04"
metadata:
  node_type: memory
  type: reference
  originSessionId: 329e3bff-d00f-4332-b1d0-aca040c2ef3c
  modified: 2026-12-04T21:41:28.024Z
---

PROD speedmerchantstest, entity UnifiedMatchingApiExecution:
- RecordActionType -> domain entity UnifiedMatchingRecordActionType (New, Changed, Update, Mixed).
- RecordSourceMode -> UnifiedMatchingRecordSourceMode (ExistingMatchedOnly, NewValuesOnly, Mixed).
Rejected (8617, rows still saved with blank column, HTTP 207): ScenarioTable (S2 both columns, 3b/3c source mode), NoChange (3a action type), ResourceSummary ServerType "Unknown" (case-sensitive ServerProfile lookup "smvmtr2" vs "SMVMTR2"), MachineName CPM01-CONNECTH (lab box not in machine list).

12/04 1M S2 (exec 10000647, WE 100011523) failed NOT from 207: the 200 rows were in PROD; WorkloadExecutionUpdateHelper's verification GET got 504 after 120 s and treated it as "no metric rows persisted".

Fixes 12/04 (uncommitted, speed-merchants): retry transient reads + honest read-failure message (WorkloadExecutionUpdateHelper), ScenarioTable -> Mixed mapping (MetricDetailUnifiedMatching.BatchRecordActionTypeFor / RecordSourceModeCodeFor), case-insensitive ServerProfile types (ReferenceDataCache). 3a NoChange: Gene chose to add it; added 12/04 21:43 UTC as UnifiedMatchingRecordActionType ID 5 (Code=Name=NoChange) via a one-off CrewChief HTTP step on SMVMTR2 (ScenarioMgt key).

PROD SQL from laptop: env var SPEEDMERCHANTS_PROD_DB_URL (machine) + `uvx --with sqlalchemy --with pyodbc python` works when the MCP is down. See [[reference_testauto_prod_sql_server]].
