# Older active work (Oct to early Nov 2026)

Moved from MEMORY.md 2026-12-07 to keep the index under its size limit.

- [CrewChief workload packs 11/04: committed; TR2 live on pack 17:56, Task 13 TR1 gated](project_crewchief_workload_packs_2026-11-04.md)
- [Pack tags 11/05: 1K/1M 4T/8T/12T + TestAutoTags ensure; reaches next box with its restore](project_crewchief_workload_packs_2026-11-05_tags.md)
- [Connect empty-model bootstrap: paused 11/04 for clean install, resume prompt inside](project_connect_empty_model_bootstrap_2026-11-04.md)
- [CrewChief Schedules + RunTestAutoWorkflow step + connect folder layout decided 11/03](project_crewchief_schedules_2026-11-03.md)
- [Matching scorecard wizard 10/29: built, uncommitted](project_matching_scorecard_wizard_2026-10-29.md) · [Connect test board + 11/02 shared/1k/1m layout](project_connect_test_board_2026-10-30.md) · [ModelSource split per size 10/28](project_modelsource_split_per_size_dbs_2026-10-28.md)
- [logpull v1.2 10/26](project_logpull_v12_gui_2026-10-26.md) · [ADO 166723 DATAS GC re-run](project_ado_166723_26r3_perf_datas_gc.md) · [CrewChief remove instance 10/21](project_crewchief_configure_remove_instance_2026-10-21.md)
- [prof setup share 10/23](project_prof_share_design_2026-10-23.md) · [profile load NAS fix 10/27](reference_profile_load_nas_clearseq.md)

## Moved from MEMORY.md 2026-12-10 (Nov to early Dec 2026)

- **[Speedy NU1900 11/30: not a build failure; fix = NuGet.config auditSources nuget.org (G30.T004 in G41); feed credential FIXED 12/04 (user NuGet.Config env-ref)](project_speedy_nu1900_auditsources_2026-11-30.md)**
- [Speedy owner answers 11/29: lab gates schedule (G15.G08 on CorpProxMox01 later), fleet-safe flag, Shuffle, perf cost per VM](project_speedy_owner_answers_2026-11-29_gates_stepsearch.md)
- **[Connect + common pack generators moved into speed-merchants CrewChief/packs/tools/generators 11/25 (0ea86a68)](project_pack_generators_in_speed_merchants_2026-11-25.md)**
- **[CrewChief ssh + WindowsContainer + SqlContainer steps 11/25: live Logs/WaitHealthy/Verify pass (a99164a8); Connect lane d6392079 + Providers fd44bd51; pair CrewChief C:/Deploy/CrewChief-Pair waits on Gene secrets](project_crewchief_container_steps_2026-11-25.md)**
- **[Profisee container: configure only on DB CREATE (reconfigure on existing DB blanks ClientId/ClusterId/S2S key, 11/27); pin --hostname; file repo account](reference_profisee_container_hostname_binding.md)**
- **[SMVMDB3 2.5M match-attr updates 11/26: Mutation AddToExisting backfill + stg RetailClient_Upd; staged, merge EXEC pending](project_smvmdb3_matchupdate_2026-11-26.md)**
- **[Competitive perf 11/23: frame as TCO per TPS (SaaS vs SaaS); data-request doc beside the Sales docx; stewardship ~1 req/s at any user label](project_competitive_perf_framing_2026-11-23.md)**
- **[Profisee SQL on Linux DBs start with isolation final-setup settings (TAI 14.4.0), sized per box](project_profisee_db_start_settings_2026-11-20.md)** · [Profisee registry: containers_updated.txt token lists all; 2026r1-r4 Windows images (win22/win25), no Linux image](reference_profisee_container_registry_2026-11-20.md)
- **[CORPSQL03 to Proxmox 11/09: now CorpProxMox01, installed 11/16; host facts, SSH key, decisions](project_corpsql03_proxmox_conversion_2026-11-09.md)**
- [QA Connect box 26R3QA 11/09: pack zip verified vs repo; doc gaps listed](project_qa_connect_box_26r3qa_2026-11-09.md)
- **[Multi-version lanes 11/09: per-lane version/build/name/prep decided; 26R4 config waits on Gene's code pull](project_multi_version_lanes_2026-11-09.md)**
- **[DATA00030/CNX00080 after restore = backup configured before last Configuration (stale service ids); every pack test configures its base at start; packs are GENERATED](reference_pack_base_backup_must_match_build.md)**
- **[Manager nested step tree + focus UI + History tab, CrewChief live step file 11/07: built, uncommitted, not deployed](project_manager_step_tree_focus_ui_2026-11-07.md)**
- **[Mid-release round runner plan 11/07: install pack + .NET TestAutoManager app (service on SMVMTR1, SQLite), lanes, status; D1-D21; 11/08 3-lane role tabs + after:all + {size} built](project_mid_release_round_runner_plan_2026-11-07.md)**
- **[Test lab + cadence: SMVM1-3 Connect/CRUD, CORPVMHA1/CORPSQL03 large, 26R3 now, 26R4 next](project_test_lab_topology_cadence.md)**
- **[DBs to copy to shared repo for a FULL CLONE (SMVM2/SMVM3) + Profisee restore-configure-rebackup rule](project_pack_backup_inventory_new_machine_2026-11-07.md)**
- **[CRUD pack 11/07: sizes, stewardship by time (1-60 min) or count (10-1000 it), full-restore reset, BR removal, schedules, proof test, 26R3T SMVM1](project_crud_pack_design_2026-11-07.md)**
- **[SMVMTR1 Connect+Matching 1K verified 11/07; SMVM2 now TR1's P2P target](project_smvmtr1_packs_verified_2026-11-07.md)**
- [Speedy posts direct to DW with real SQL types; Profisee metrics store raw seconds](project_speedy_posts_direct_to_dw.md)
- [Matching test board: SMVMTR1 /MatchingTesting/Status.html, BOARD data + build-status.sh](project_matching_test_board_2026-11-05.md)
- **[Pack docs = CrewChief in-app help 'Packs' only; Connect = blueprint for Matching/CRUD; runner checked in 11/06](project_pack_docs_in_app_help_2026-11-06.md)**
- [Post-run collection slow: 3c records matching never touches](reference_postrun_collection_slow_dns_outage_2026-10-29.md) · [manual monitor marker insert](reference_manual_monitor_marker_insert.md)
- [PROD TestAuto SQL = wus2-pc-profisee-sqlserver-0 / pc-speedmr-prd-db via speedmerchants-prod-mssql MCP](reference_testauto_prod_sql_server.md)
- **[speedmerchantstest REST = PROD DB; step config >4000 chars stored NULL silently; {% %} escape](reference_scenariomgt_rest_writes_prod_4000_limit.md)**
- **[TestAuto restart mid-run orphans the Poll job: run stays Running forever, metrics lost](reference_testauto_restart_orphans_running_scenario.md)**
- **[Profisee services stay cold after recycle/restore: warm via /rest/health or Monitor drains nothing](reference_profisee_cold_service_after_recycle.md)**
- [Portal hangs, health green: Data ShiftPartitions job holds Sch-M on t$Entity behind matching; kill = Hangfire retry](reference_partition_job_blocks_portal_during_matching.md)
- **[Agent verification 11/22: framework v1 done (4 kinds, gates, B1-B8, rubric), 5 assessments; next Speedy v1 assessment + profile; route census maybe superseded](project_speedy_agent_verification_requirements_2026-11-22.md)**
- **[1M S1 on 26.4.0.746 fails: matching SaveHasTokensAsync deadlocks (f3ef33233), strategy cancelled; TestAuto Idle poll stays green 12/02](reference_matching_hastoken_deadlock_26_4_2026-12-02.md)**
