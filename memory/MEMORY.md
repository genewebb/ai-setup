Index of memories: one short line per entry, with detail in the files. Topic entries are in the sub-indexes below. Rules that apply in every session stay here.

## Sub-indexes (open the one that matches the task)
- [Profisee / Connect / Matching / Monitor](index_profisee_platform.md) · [TestAuto](index_testauto.md) · [CrewChief](index_crewchief.md) · [Speedy/TestAuto UI rules](index_speedy_ui.md)
- [Claude harness, ai-setup, profile, machine config](index_claude_harness.md) · [Infra, shell, misc](index_infra_misc.md) · [Stream kit + host](index_stream_host_kit.md)
- [vNext/Speedy plan + design](index_vnext_plan_design.md) · [Speedy requirements + trackers](index_speedy_requirements.md)

## How Gene wants me to work
- [Voice = caveman + Truth format](feedback_voice_caveman_plus_truth_format.md) · **[EVERY decision = AskUserQuestion + recommendation](feedback_questions_via_askuserquestion.md)** · [prompts: FULL paths + Suggestion block](feedback_prompts_full_paths_with_suggestions.md)
- Workstyle: [do it right, never patch](feedback_do_it_right_not_a_patch.md) · [plain English + before/after](feedback_explain_plain_english_with_example.md) · [verify, no guessing](feedback_verify_no_guessing.md) · [scope discipline](feedback_scope_discipline.md) · [implement autonomously](feedback_implement_autonomously.md) · [review whole subsystem](feedback_review_whole_subsystem_not_serially.md) · [full script every iteration](feedback_full_script_every_iteration.md) · [user rebuilds app](feedback_user_rebuilds_app.md)
- [Kit proposals: stage doc in D:\Laptop, planner reads it and files kit inbox in order; keep the prompt short](feedback_kit_proposals_via_planner.md)
- **[SMVMTR1 can't read Q:; stage files in \\SMVMTR1\d$\Laptop and use D:\Laptop paths in prompts](reference_smvmtr1_staging_d_laptop.md)**
- [git pull --ff-only before tasks; read SMVMTR1 .streams by UNC (safe.directory=*)](feedback_git_pull_before_tasks_smvmtr1_read_ok.md)
- [Gene doing steps by hand: ONE step per reply](feedback_one_step_at_a_time_when_troubleshooting.md) · [Asked "what is the command" = command only, run nothing](feedback_command_question_answer_only.md)
- [Lucid MCP works: flowchart recipe + first doc 11/02](reference_lucid_mcp_flowcharts.md)
- [Long runs self-drive with /loop](feedback_always_make_long_runs_unattended.md) · [run independent tasks in parallel](feedback_run_parallel_when_possible.md) · [Copy before probing; NEVER git checkout to undo](feedback_copy_before_probe_never_git_checkout.md)
- **[API key set+verified after EVERY Profisee restore/configure, no exceptions; Test-Pack R-key](feedback_api_key_after_every_restore_configure.md)**
- [Rerun a Matching scenario = restore its start backup first, never on dirty state](feedback_rerun_scenario_from_its_start_backup.md)
- [Mutation = TestData.Mutation engine, strategy fields only, never append text](feedback_use_testdata_mutation_engine.md)
- [No machine names in comments/descriptions; machine values only in reference data](feedback_no_machine_names_in_comments.md)
- [CA1416 warnings expected (Linux transition), never report](feedback_ca1416_expected_linux_transition.md)
- **[No pipelines for non-product code (Speedy, speed-merchants): missing pipeline = accepted gap, never an action item](feedback_no_pipelines_for_non_product_code.md)**
- [Testing: integration over unit](feedback_testing_philosophy_integration_over_unit.md) · [Libraries: FREE OSS only (MIT/Apache)](feedback_free_oss_only_no_revenue_gated_libs.md)
- Code: [centralize constants](feedback_centralize_constants.md) · [207 not success](feedback_207_not_success.md) · [record codes from response](feedback_recordcode_from_response.md) · [reuse PathAndQueryBuilder](feedback_rest_reuse_path_query_utility.md) · [reuse config sections](feedback_reuse_existing_config_sections.md) · [atomic tests](feedback_tests_must_be_atomic.md) · [no outside fixtures](feedback_unit_tests_no_outside_artifacts.md) · [tech stack](project_tech_stack.md) · [DI factory lambda hides missing dep](reference_factory_lambda_hides_missing_di_dependency.md) · [read path that WRITES fails under load](reference_read_path_that_writes_fails_under_load.md)

## Git and safety (always apply)
- Git: [commits OK in speedmerchants, NEVER in speed-merchants](feedback_no_commits.md) · **[shared ADO repos: never commit/push main, branch + PR](feedback_no_direct_commits_to_main_pr_only.md)** · [worktrees allowed, must integrate](feedback_worktrees_allowed_must_integrate.md) · [dual accounts, no gh](project_git_config.md) · [GCM: pin user in URL](reference_gcm_two_github_accounts_pin_username.md) · [status vs diff](reference_git_status_vs_diff_no_head.md) · [no binary check-ins](feedback_no_binary_checkins.md)
- **[Test keys: never warn about exposure or rotation](feedback_test_keys_no_warnings.md)** · **[Profisee 401 body echoes the API key: never print it](reference_profisee_gateway_401_echoes_api_key.md)** · **[Connect SC import echoes Snowflake private key](reference_connect_sc_import_echoes_snowflake_private_key.md)**
- **Connect: NEVER delete an entity Connect didn't create** (see [index_profisee_platform](index_profisee_platform.md)) · [CORPLTR94 local Profisee instances: Gene picks which run; /profisee = 26R3 GA, Matching target 11/05](project_local_two_profisee_installs_required.md)
- **[ai-setup rollout = prof setup reload / prof setup push / prof streams update](feedback_ai_setup_rollout_via_prof.md)** · [ai-setup git flow: work/<change> branch, both clones clean first](project_ai_setup_branch_workflow_2026-10-18.md)

## Environment
- **[Laptop shell = CORP\agenewe, not genewe](reference_corp_dual_accounts.md)** · [runs Claude elevated by choice](feedback_runs_elevated_by_choice.md) · [Key repos](project_repos.md) · [workspace start](project_workspace_start_convention.md)
- [vNext = SPEEDY, light speed humor](feedback_call_it_speedy_with_speed_humor.md) · [CDP = Common Data Platform, not Chrome DevTools](reference_cdp_is_common_data_platform.md)
- [Seq events also in SQL: logging.tSystemLog (Profisee DB + PROD speedmerchants)](reference_systemlog_table.md)

## Active work (newest first; full status in each file)
- **[Matching metric 207s = values missing from PROD domain lists; 1M S2 12/04 failed on a 504 summary read, rows were saved; fixes uncommitted](reference_unified_matching_207_domain_gaps_2026-12-04.md)**
- **[Scorecard page export 12/03: one-sheet Copy/Save page BUILT (uncommitted), all cards ticked by default](project_scorecard_page_export_2026-12-03.md)**
- **[Scorecard Run time view 12/03: approved v2, Batch/Connect/Matching Latency + Connect workflow-run timeline; Stewardship out](project_scorecard_run_time_view_2026-12-03.md)**
- **[Matching index skips records (stamp vs ID order): bug, fixed in matching 28abed1da 11/12, SMVM2 26.4.0 build 9201562ec lacks it; sparse NULLs are data](reference_matching_index_skip_stamp_order_bug_2026-12-02.md)**
- **[Test server 12/01 DECIDED: no TA/CC Linux port; IaaS Windows drives testing until Speedy (v1 parity, dial v2)](project_test_server_linux_speedy_v1_2026-12-01.md)**
- **[CorpProxMox01 lab 12/02: cclab1-5 names via host nginx, LE cert pull, Entra app + CorpProxMox01Lab secrets; pair3 rebuilt on cclab1 12/02 17:19, Entra sign-in reaches Profisee; 12/03 Entra admin + Speed_Merchants GROUP sign-in WORK (groups claim + common-admin-group-set, 3447519a); next AD group for Windows packs; lab runner = C:\Deploy\CrewChief-Lab data + deployed cli](project_lab_names_signin_cert_2026-12-02.md)**
- **[Speedy NU1900 11/30: not a build failure; fix = NuGet.config auditSources nuget.org (G30.T004 in G41); feed credential still broken](project_speedy_nu1900_auditsources_2026-11-30.md)**
- [Speedy owner answers 11/29: lab gates schedule (G15.G08 on CorpProxMox01 later), fleet-safe flag, Shuffle, perf cost per VM](project_speedy_owner_answers_2026-11-29_gates_stepsearch.md)
- **[Isolation testing moved to SMVMTR1 11/18: master = D:\devops\repos\speed-merchants\docs\isolation (START-HERE, note 11 stop point); test plan page + publish.sh](project_isolation_test_plan_page_2026-11-17.md)** · [TestAutoIsolation harness history](project_testautoisolation_2026-11-13.md) · [git OK on TAI 11/18](feedback_git_ok_testautoisolation_2026-11-18.md) · **[post progress to In Progress tab via progress.py](feedback_isolation_in_progress_tab_2026-11-18.md)** · [11/18 decisions: A first, reboot OK, API open, I bump 14.0.0](project_isolation_smvmtr1_decisions_2026-11-18.md) · **[Isolation goal = no cross-impact; speed gains are by-product](feedback_isolation_goal_not_performance_2026-11-18.md)** · **[Status/ETA = container isolation; SQL flip is a separate problem](feedback_isolation_status_frame_container_isolation_2026-11-19.md)**
- **[Isolation 11/23: bulk = U5 multiqueue (queues=vCPUs) + P7 after P5; gate fails = undo + ask; Connect 1K time test; gate rules + 9th drive slot 2 approved; U5 + 256 MB gates FAILED, FINAL VERDICT 11/23 21:55 = isolated, bulk reported only; 11/24 CLOSED, huge pages not the scan cause, next = real Profisee containers on node 3](project_isolation_decisions_2026-11-23.md)**
- **[Connect + common pack generators moved into speed-merchants CrewChief/packs/tools/generators 11/25 (0ea86a68)](project_pack_generators_in_speed_merchants_2026-11-25.md)**
- **[CrewChief ssh + WindowsContainer + SqlContainer steps 11/25: live Logs/WaitHealthy/Verify pass (a99164a8); Connect lane d6392079 + Providers fd44bd51; pair CrewChief C:/Deploy/CrewChief-Pair waits on Gene secrets](project_crewchief_container_steps_2026-11-25.md)**
- **[Profisee container: configure only on DB CREATE (reconfigure on existing DB blanks ClientId/ClusterId/S2S key, 11/27); pin --hostname; file repo account](reference_profisee_container_hostname_binding.md)**
- [WS2025 VMs: always newest eval ISO in S:\ISOs](feedback_ws2025_eval_iso_latest.md)
- **[SMVMDB3 2.5M match-attr updates 11/26: Mutation AddToExisting backfill + stg RetailClient_Upd; staged, merge EXEC pending](project_smvmdb3_matchupdate_2026-11-26.md)**
- **[Competitive perf 11/23: frame as TCO per TPS (SaaS vs SaaS); data-request doc beside the Sales docx; stewardship ~1 req/s at any user label](project_competitive_perf_framing_2026-11-23.md)**
- [Travel kit 11/23: C:\Travel baseline 3-way NAS sync, both-shell drive letters, prof travel / prof nas installed; ai-setup main unpushed](project_travel_kit_nas_sync_2026-11-23.md)
- [Isolation 11/22: real Windows containers can be adjusted when used; don't hold verdict for tuning](project_isolation_windows_containers_adjustable_2026-11-22.md)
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
- **[Red is red: fix the check, never explain a false red away; building blocks declare caller values in 'inputs'](feedback_red_is_red_declared_inputs.md)**
- **[Each pack own ModelSource<Pack> DB, name only from <family>/databases:ModelSourceDB (SQL, service configs, TestAuto)](feedback_pack_own_source_database.md)**
- **[Tags used on workflows (incl. AUTO: IDs) must exist in TestAutoTags](feedback_tags_must_exist_in_testautotags.md)**
- [Speedy posts direct to DW with real SQL types; Profisee metrics store raw seconds](project_speedy_posts_direct_to_dw.md)
- [Matching test board: SMVMTR1 /MatchingTesting/Status.html, BOARD data + build-status.sh](project_matching_test_board_2026-11-05.md)
- [CrewChief workload packs 11/04: committed; TR2 live on pack 17:56, Task 13 TR1 gated](project_crewchief_workload_packs_2026-11-04.md)
- [Pack tags 11/05: 1K/1M 4T/8T/12T + TestAutoTags ensure; reaches next box with its restore](project_crewchief_workload_packs_2026-11-05_tags.md)
- **[Pack docs = CrewChief in-app help 'Packs' only; Connect = blueprint for Matching/CRUD; runner checked in 11/06](project_pack_docs_in_app_help_2026-11-06.md)**
- [Connect empty-model bootstrap: paused 11/04 for clean install, resume prompt inside](project_connect_empty_model_bootstrap_2026-11-04.md)
- [CrewChief Schedules + RunTestAutoWorkflow step + connect folder layout decided 11/03](project_crewchief_schedules_2026-11-03.md)
- [Matching scorecard wizard 10/29: built, uncommitted](project_matching_scorecard_wizard_2026-10-29.md) · [Connect test board + 11/02 shared/1k/1m layout](project_connect_test_board_2026-10-30.md) · [ModelSource split per size 10/28](project_modelsource_split_per_size_dbs_2026-10-28.md)
- [Post-run collection slow: 3c records matching never touches](reference_postrun_collection_slow_dns_outage_2026-10-29.md) · [manual monitor marker insert](reference_manual_monitor_marker_insert.md)
- [logpull v1.2 10/26](project_logpull_v12_gui_2026-10-26.md) · [ADO 166723 DATAS GC re-run](project_ado_166723_26r3_perf_datas_gc.md) · [CrewChief remove instance 10/21](project_crewchief_configure_remove_instance_2026-10-21.md)
- [prof setup share 10/23](project_prof_share_design_2026-10-23.md) · [profile load NAS fix 10/27](reference_profile_load_nas_clearseq.md)
- [PROD TestAuto SQL = wus2-pc-profisee-sqlserver-0 / pc-speedmr-prd-db via speedmerchants-prod-mssql MCP](reference_testauto_prod_sql_server.md)
- **[speedmerchantstest REST = PROD DB; step config >4000 chars stored NULL silently; {% %} escape](reference_scenariomgt_rest_writes_prod_4000_limit.md)**
- **[TestAuto restart mid-run orphans the Poll job: run stays Running forever, metrics lost](reference_testauto_restart_orphans_running_scenario.md)**
- **[Profisee services stay cold after recycle/restore: warm via /rest/health or Monitor drains nothing](reference_profisee_cold_service_after_recycle.md)**
- [Portal hangs, health green: Data ShiftPartitions job holds Sch-M on t$Entity behind matching; kill = Hangfire retry](reference_partition_job_blocks_portal_during_matching.md)
- **[Agent verification 11/22: framework v1 done (4 kinds, gates, B1-B8, rubric), 5 assessments; next Speedy v1 assessment + profile; route census maybe superseded](project_speedy_agent_verification_requirements_2026-11-22.md)**
- **[1M S1 on 26.4.0.746 fails: matching SaveHasTokensAsync deadlocks (f3ef33233), strategy cancelled; TestAuto Idle poll stays green 12/02](reference_matching_hastoken_deadlock_26_4_2026-12-02.md)**
Index of memories: one short line per entry, with detail in the files. Topic entries are in the sub-indexes below. Rules that apply in every session stay here.

## Sub-indexes (open the one that matches the task)
- [Profisee / Connect / Matching / Monitor](index_profisee_platform.md) · [TestAuto](index_testauto.md) · [CrewChief](index_crewchief.md) · [Speedy/TestAuto UI rules](index_speedy_ui.md)
- [Claude harness, ai-setup, profile, machine config](index_claude_harness.md) · [Infra, shell, misc](index_infra_misc.md) · [Stream kit + host](index_stream_host_kit.md)
- [vNext/Speedy plan + design](index_vnext_plan_design.md) · [Speedy requirements + trackers](index_speedy_requirements.md)

## How Gene wants me to work
- [Voice = caveman + Truth format](feedback_voice_caveman_plus_truth_format.md) · **[EVERY decision = AskUserQuestion + recommendation](feedback_questions_via_askuserquestion.md)** · [prompts: FULL paths + Suggestion block](feedback_prompts_full_paths_with_suggestions.md)
- Workstyle: [do it right, never patch](feedback_do_it_right_not_a_patch.md) · [plain English + before/after](feedback_explain_plain_english_with_example.md) · [verify, no guessing](feedback_verify_no_guessing.md) · [scope discipline](feedback_scope_discipline.md) · [implement autonomously](feedback_implement_autonomously.md) · [review whole subsystem](feedback_review_whole_subsystem_not_serially.md) · [full script every iteration](feedback_full_script_every_iteration.md) · [user rebuilds app](feedback_user_rebuilds_app.md)
- [Kit proposals: stage doc in D:\Laptop, planner reads it and files kit inbox in order; keep the prompt short](feedback_kit_proposals_via_planner.md)
- **[SMVMTR1 can't read Q:; stage files in \\SMVMTR1\d$\Laptop and use D:\Laptop paths in prompts](reference_smvmtr1_staging_d_laptop.md)**
- [git pull --ff-only before tasks; read SMVMTR1 .streams by UNC (safe.directory=*)](feedback_git_pull_before_tasks_smvmtr1_read_ok.md)
- [Gene doing steps by hand: ONE step per reply](feedback_one_step_at_a_time_when_troubleshooting.md) · [Asked "what is the command" = command only, run nothing](feedback_command_question_answer_only.md)
- [Lucid MCP works: flowchart recipe + first doc 11/02](reference_lucid_mcp_flowcharts.md)
- [Long runs self-drive with /loop](feedback_always_make_long_runs_unattended.md) · [run independent tasks in parallel](feedback_run_parallel_when_possible.md) · [Copy before probing; NEVER git checkout to undo](feedback_copy_before_probe_never_git_checkout.md)
- **[API key set+verified after EVERY Profisee restore/configure, no exceptions; Test-Pack R-key](feedback_api_key_after_every_restore_configure.md)**
- [Rerun a Matching scenario = restore its start backup first, never on dirty state](feedback_rerun_scenario_from_its_start_backup.md)
- [Mutation = TestData.Mutation engine, strategy fields only, never append text](feedback_use_testdata_mutation_engine.md)
- [No machine names in comments/descriptions; machine values only in reference data](feedback_no_machine_names_in_comments.md)
- [CA1416 warnings expected (Linux transition), never report](feedback_ca1416_expected_linux_transition.md)
- **[No pipelines for non-product code (Speedy, speed-merchants): missing pipeline = accepted gap, never an action item](feedback_no_pipelines_for_non_product_code.md)**
- [Testing: integration over unit](feedback_testing_philosophy_integration_over_unit.md) · [Libraries: FREE OSS only (MIT/Apache)](feedback_free_oss_only_no_revenue_gated_libs.md)
- Code: [centralize constants](feedback_centralize_constants.md) · [207 not success](feedback_207_not_success.md) · [record codes from response](feedback_recordcode_from_response.md) · [reuse PathAndQueryBuilder](feedback_rest_reuse_path_query_utility.md) · [reuse config sections](feedback_reuse_existing_config_sections.md) · [atomic tests](feedback_tests_must_be_atomic.md) · [no outside fixtures](feedback_unit_tests_no_outside_artifacts.md) · [tech stack](project_tech_stack.md) · [DI factory lambda hides missing dep](reference_factory_lambda_hides_missing_di_dependency.md) · [read path that WRITES fails under load](reference_read_path_that_writes_fails_under_load.md)

## Git and safety (always apply)
- Git: [commits OK in speedmerchants, NEVER in speed-merchants](feedback_no_commits.md) · **[shared ADO repos: never commit/push main, branch + PR](feedback_no_direct_commits_to_main_pr_only.md)** · [worktrees allowed, must integrate](feedback_worktrees_allowed_must_integrate.md) · [dual accounts, no gh](project_git_config.md) · [GCM: pin user in URL](reference_gcm_two_github_accounts_pin_username.md) · [status vs diff](reference_git_status_vs_diff_no_head.md) · [no binary check-ins](feedback_no_binary_checkins.md)
- **[Test keys: never warn about exposure or rotation](feedback_test_keys_no_warnings.md)** · **[Profisee 401 body echoes the API key: never print it](reference_profisee_gateway_401_echoes_api_key.md)** · **[Connect SC import echoes Snowflake private key](reference_connect_sc_import_echoes_snowflake_private_key.md)**
- **Connect: NEVER delete an entity Connect didn't create** (see [index_profisee_platform](index_profisee_platform.md)) · [CORPLTR94 local Profisee instances: Gene picks which run; /profisee = 26R3 GA, Matching target 11/05](project_local_two_profisee_installs_required.md)
- **[ai-setup rollout = prof setup reload / prof setup push / prof streams update](feedback_ai_setup_rollout_via_prof.md)** · [ai-setup git flow: work/<change> branch, both clones clean first](project_ai_setup_branch_workflow_2026-10-18.md)

## Environment
- **[Laptop shell = CORP\agenewe, not genewe](reference_corp_dual_accounts.md)** · [runs Claude elevated by choice](feedback_runs_elevated_by_choice.md) · [Key repos](project_repos.md) · [workspace start](project_workspace_start_convention.md)
- [vNext = SPEEDY, light speed humor](feedback_call_it_speedy_with_speed_humor.md) · [CDP = Common Data Platform, not Chrome DevTools](reference_cdp_is_common_data_platform.md)
- [Seq events also in SQL: logging.tSystemLog (Profisee DB + PROD speedmerchants)](reference_systemlog_table.md)

## Active work (newest first; full status in each file)
- **[Admin group Super Admin after every key set (lab, install, connect, crud, matching, matching-large) 12/03: speed-merchants 4309b178 + 56bd37a8, ai-setup bug branch 3930cb6 + 046abd1](project_admin_group_in_packs_2026-12-03.md)**
- **[Matching index skips records (stamp vs ID order): bug, fixed in matching 28abed1da 11/12, SMVM2 26.4.0 build 9201562ec lacks it; sparse NULLs are data](reference_matching_index_skip_stamp_order_bug_2026-12-02.md)**
- **[Test server 12/01 DECIDED: no TA/CC Linux port; IaaS Windows drives testing until Speedy (v1 parity, dial v2)](project_test_server_linux_speedy_v1_2026-12-01.md)**
- **[CorpProxMox01 lab 12/02: cclab1-5 names via host nginx, LE cert pull, Entra app + CorpProxMox01Lab secrets; pair3 rebuilt on cclab1 12/02 17:19, Entra sign-in reaches Profisee; 12/03 Entra admin + Speed_Merchants GROUP sign-in WORK (groups claim + common-admin-group-set, 3447519a); next AD group for Windows packs; lab runner = C:\Deploy\CrewChief-Lab data + deployed cli](project_lab_names_signin_cert_2026-12-02.md)**
- **[Speedy NU1900 11/30: not a build failure; fix = NuGet.config auditSources nuget.org (G30.T004 in G41); feed credential still broken](project_speedy_nu1900_auditsources_2026-11-30.md)**
- [Speedy owner answers 11/29: lab gates schedule (G15.G08 on CorpProxMox01 later), fleet-safe flag, Shuffle, perf cost per VM](project_speedy_owner_answers_2026-11-29_gates_stepsearch.md)
- **[Isolation testing moved to SMVMTR1 11/18: master = D:\devops\repos\speed-merchants\docs\isolation (START-HERE, note 11 stop point); test plan page + publish.sh](project_isolation_test_plan_page_2026-11-17.md)** · [TestAutoIsolation harness history](project_testautoisolation_2026-11-13.md) · [git OK on TAI 11/18](feedback_git_ok_testautoisolation_2026-11-18.md) · **[post progress to In Progress tab via progress.py](feedback_isolation_in_progress_tab_2026-11-18.md)** · [11/18 decisions: A first, reboot OK, API open, I bump 14.0.0](project_isolation_smvmtr1_decisions_2026-11-18.md) · **[Isolation goal = no cross-impact; speed gains are by-product](feedback_isolation_goal_not_performance_2026-11-18.md)** · **[Status/ETA = container isolation; SQL flip is a separate problem](feedback_isolation_status_frame_container_isolation_2026-11-19.md)**
- **[Isolation 11/23: bulk = U5 multiqueue (queues=vCPUs) + P7 after P5; gate fails = undo + ask; Connect 1K time test; gate rules + 9th drive slot 2 approved; U5 + 256 MB gates FAILED, FINAL VERDICT 11/23 21:55 = isolated, bulk reported only; 11/24 CLOSED, huge pages not the scan cause, next = real Profisee containers on node 3](project_isolation_decisions_2026-11-23.md)**
- **[Connect + common pack generators moved into speed-merchants CrewChief/packs/tools/generators 11/25 (0ea86a68)](project_pack_generators_in_speed_merchants_2026-11-25.md)**
- **[CrewChief ssh + WindowsContainer + SqlContainer steps 11/25: live Logs/WaitHealthy/Verify pass (a99164a8); Connect lane d6392079 + Providers fd44bd51; pair CrewChief C:/Deploy/CrewChief-Pair waits on Gene secrets](project_crewchief_container_steps_2026-11-25.md)**
- **[Profisee container: configure only on DB CREATE (reconfigure on existing DB blanks ClientId/ClusterId/S2S key, 11/27); pin --hostname; file repo account](reference_profisee_container_hostname_binding.md)**
- [WS2025 VMs: always newest eval ISO in S:\ISOs](feedback_ws2025_eval_iso_latest.md)
- **[SMVMDB3 2.5M match-attr updates 11/26: Mutation AddToExisting backfill + stg RetailClient_Upd; staged, merge EXEC pending](project_smvmdb3_matchupdate_2026-11-26.md)**
- **[Competitive perf 11/23: frame as TCO per TPS (SaaS vs SaaS); data-request doc beside the Sales docx; stewardship ~1 req/s at any user label](project_competitive_perf_framing_2026-11-23.md)**
- [Travel kit 11/23: C:\Travel baseline 3-way NAS sync, both-shell drive letters, prof travel / prof nas installed; ai-setup main unpushed](project_travel_kit_nas_sync_2026-11-23.md)
- [Isolation 11/22: real Windows containers can be adjusted when used; don't hold verdict for tuning](project_isolation_windows_containers_adjustable_2026-11-22.md)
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
- **[Red is red: fix the check, never explain a false red away; building blocks declare caller values in 'inputs'](feedback_red_is_red_declared_inputs.md)**
- **[Each pack own ModelSource<Pack> DB, name only from <family>/databases:ModelSourceDB (SQL, service configs, TestAuto)](feedback_pack_own_source_database.md)**
- **[Tags used on workflows (incl. AUTO: IDs) must exist in TestAutoTags](feedback_tags_must_exist_in_testautotags.md)**
- [Speedy posts direct to DW with real SQL types; Profisee metrics store raw seconds](project_speedy_posts_direct_to_dw.md)
- [Matching test board: SMVMTR1 /MatchingTesting/Status.html, BOARD data + build-status.sh](project_matching_test_board_2026-11-05.md)
- [CrewChief workload packs 11/04: committed; TR2 live on pack 17:56, Task 13 TR1 gated](project_crewchief_workload_packs_2026-11-04.md)
- [Pack tags 11/05: 1K/1M 4T/8T/12T + TestAutoTags ensure; reaches next box with its restore](project_crewchief_workload_packs_2026-11-05_tags.md)
- **[Pack docs = CrewChief in-app help 'Packs' only; Connect = blueprint for Matching/CRUD; runner checked in 11/06](project_pack_docs_in_app_help_2026-11-06.md)**
- [Connect empty-model bootstrap: paused 11/04 for clean install, resume prompt inside](project_connect_empty_model_bootstrap_2026-11-04.md)
- [CrewChief Schedules + RunTestAutoWorkflow step + connect folder layout decided 11/03](project_crewchief_schedules_2026-11-03.md)
- [Matching scorecard wizard 10/29: built, uncommitted](project_matching_scorecard_wizard_2026-10-29.md) · [Connect test board + 11/02 shared/1k/1m layout](project_connect_test_board_2026-10-30.md) · [ModelSource split per size 10/28](project_modelsource_split_per_size_dbs_2026-10-28.md)
- [Post-run collection slow: 3c records matching never touches](reference_postrun_collection_slow_dns_outage_2026-10-29.md) · [manual monitor marker insert](reference_manual_monitor_marker_insert.md)
- [logpull v1.2 10/26](project_logpull_v12_gui_2026-10-26.md) · [ADO 166723 DATAS GC re-run](project_ado_166723_26r3_perf_datas_gc.md) · [CrewChief remove instance 10/21](project_crewchief_configure_remove_instance_2026-10-21.md)
- [prof setup share 10/23](project_prof_share_design_2026-10-23.md) · [profile load NAS fix 10/27](reference_profile_load_nas_clearseq.md)
- [PROD TestAuto SQL = wus2-pc-profisee-sqlserver-0 / pc-speedmr-prd-db via speedmerchants-prod-mssql MCP](reference_testauto_prod_sql_server.md)
- **[speedmerchantstest REST = PROD DB; step config >4000 chars stored NULL silently; {% %} escape](reference_scenariomgt_rest_writes_prod_4000_limit.md)**
- **[TestAuto restart mid-run orphans the Poll job: run stays Running forever, metrics lost](reference_testauto_restart_orphans_running_scenario.md)**
- **[Profisee services stay cold after recycle/restore: warm via /rest/health or Monitor drains nothing](reference_profisee_cold_service_after_recycle.md)**
- [Portal hangs, health green: Data ShiftPartitions job holds Sch-M on t$Entity behind matching; kill = Hangfire retry](reference_partition_job_blocks_portal_during_matching.md)
- **[Agent verification 11/22: framework v1 done (4 kinds, gates, B1-B8, rubric), 5 assessments; next Speedy v1 assessment + profile; route census maybe superseded](project_speedy_agent_verification_requirements_2026-11-22.md)**
- **[1M S1 on 26.4.0.746 fails: matching SaveHasTokensAsync deadlocks (f3ef33233), strategy cancelled; TestAuto Idle poll stays green 12/02](reference_matching_hastoken_deadlock_26_4_2026-12-02.md)**
