Index of memories: one short line per entry, with detail in the files. Topic entries are in the sub-indexes below. Rules that apply in every session stay here.

## Sub-indexes (open the one that matches the task)
- [Profisee / Connect / Matching / Monitor](index_profisee_platform.md) · [TestAuto](index_testauto.md) · [CrewChief](index_crewchief.md) · [Speedy/TestAuto UI rules](index_speedy_ui.md)
- [Claude harness, ai-setup, profile, machine config](index_claude_harness.md) · [Infra, shell, misc](index_infra_misc.md) · [Stream kit + host](index_stream_host_kit.md) · [Isolation (closed 11/24), HomeAI, travel kit](index_isolation_homeai_travel.md)
- **[Active work, newest first: open when the task touches current lab, pack, Speedy or stream work](index_active_work.md)**
- [vNext/Speedy plan + design](index_vnext_plan_design.md) · [Speedy requirements + trackers](index_speedy_requirements.md)

## How Gene wants me to work
- [Voice = caveman + Truth format](feedback_voice_caveman_plus_truth_format.md) · **[EVERY decision = AskUserQuestion + recommendation](feedback_questions_via_askuserquestion.md)** · [prompts: FULL paths + Suggestion block](feedback_prompts_full_paths_with_suggestions.md)
- Workstyle: [do it right, never patch](feedback_do_it_right_not_a_patch.md) · [plain English + before/after](feedback_explain_plain_english_with_example.md) · [verify, no guessing](feedback_verify_no_guessing.md) · [scope discipline](feedback_scope_discipline.md) · [implement autonomously](feedback_implement_autonomously.md) · [review whole subsystem](feedback_review_whole_subsystem_not_serially.md) · [full script every iteration](feedback_full_script_every_iteration.md) · [user rebuilds app](feedback_user_rebuilds_app.md)
- [CORPLTR94 = laptop, never a lab/pack rollout box; CORPLTR94 in pack git = placeholder](feedback_corpltr94_not_a_rollout_box.md)
- **[Lab data NEVER goes back to IaaS/Azure (incl. SMVMTR1 E:\LabSeeds); saves stay on lab host (Gene 12/10)](feedback_lab_nothing_back_to_azure_2026-12-10.md)**
- **[NO changes to IaaS boxes (SMVMTR1-3 data, SMVM/SMVMDB 1-3) from 12/06; lab harnesses + pairs only](feedback_no_iaas_changes_lab_only_2026-12-06.md)**
- [Kit proposals: stage doc in D:\Laptop, planner reads it and files kit inbox in order; keep the prompt short](feedback_kit_proposals_via_planner.md)
- **[SMVMTR1 can't read Q:; stage files in \\SMVMTR1\d$\Laptop and use D:\Laptop paths in prompts](reference_smvmtr1_staging_d_laptop.md)**
- [git pull --ff-only before tasks; read SMVMTR1 .streams by UNC (safe.directory=*)](feedback_git_pull_before_tasks_smvmtr1_read_ok.md)
- **[Gene's terminal = PowerShell: never give bash samples; `!` runs bash, so use `! pwsh -NoProfile -File x.ps1` (12/10)](feedback_gene_terminal_is_powershell_2026-12-10.md)**
- [Gene doing steps by hand: ONE step per reply](feedback_one_step_at_a_time_when_troubleshooting.md) · [Asked "what is the command" = command only, run nothing](feedback_command_question_answer_only.md)
- [Lucid = claude.ai connector (after /login): recipe, lab doc 12/06](reference_lucid_mcp_flowcharts.md)
- **[Lab: installs + deleting images/items the multi-release goal needs are pre-approved (12/06); IaaS still off-limits](feedback_lab_installs_and_deletes_preapproved_2026-12-06.md)**
- [Lab status every 15 min = table Release x Matching/CRUD/Connect (x = passed) + 2 lines max (12/07)](feedback_lab_status_format_2026-12-06.md)
- [Drain running work before a blocking AskUserQuestion; idle 2.5 h on 12/07](feedback_drain_work_before_blocking_question_2026-12-07.md)
- **[Never wait on a stale run: poll loops check worker liveness + hard timeout + boot-time reboot check; check background work every 30 min (12/06)](feedback_no_stale_waits_check_liveness_2026-12-06.md)**
- [Long runs self-drive with /loop](feedback_always_make_long_runs_unattended.md) · [run independent tasks in parallel](feedback_run_parallel_when_possible.md) · [Copy before probing; NEVER git checkout to undo](feedback_copy_before_probe_never_git_checkout.md)
- **[API key set+verified after EVERY Profisee restore/configure, no exceptions; Test-Pack R-key](feedback_api_key_after_every_restore_configure.md)**
- [Rerun a Matching scenario = restore its start backup first, never on dirty state](feedback_rerun_scenario_from_its_start_backup.md)
- [Mutation = TestData.Mutation engine, strategy fields only, never append text](feedback_use_testdata_mutation_engine.md)
- [No machine names in comments/descriptions; machine values only in reference data](feedback_no_machine_names_in_comments.md)
- [CA1416 warnings expected (Linux transition), never report](feedback_ca1416_expected_linux_transition.md)
- **[No pipelines for non-product code (Speedy, speed-merchants): missing pipeline = accepted gap, never an action item](feedback_no_pipelines_for_non_product_code.md)**
- [Testing: integration over unit](feedback_testing_philosophy_integration_over_unit.md) · [Libraries: FREE OSS only (MIT/Apache)](feedback_free_oss_only_no_revenue_gated_libs.md)
- Code: [centralize constants](feedback_centralize_constants.md) · [207 not success](feedback_207_not_success.md) · [record codes from response](feedback_recordcode_from_response.md) · [reuse PathAndQueryBuilder](feedback_rest_reuse_path_query_utility.md) · [reuse config sections](feedback_reuse_existing_config_sections.md) · [atomic tests](feedback_tests_must_be_atomic.md) · [no outside fixtures](feedback_unit_tests_no_outside_artifacts.md) · [tech stack](project_tech_stack.md) · [DI factory lambda hides missing dep](reference_factory_lambda_hides_missing_di_dependency.md) · [read path that WRITES fails under load](reference_read_path_that_writes_fails_under_load.md)

- **[Memory = file auto-memory ONLY (12/10): knowledge graph, Qdrant, vault 03 Shared\Memory retired; new active-work lines go in index_active_work.md](project_memory_stores_retired_2026-12-10.md)**

## Git and safety (always apply)
- Git: [commits OK in speedmerchants, NEVER in speed-merchants](feedback_no_commits.md) · **[shared ADO repos: never commit/push main, branch + PR](feedback_no_direct_commits_to_main_pr_only.md)** · [worktrees allowed, must integrate](feedback_worktrees_allowed_must_integrate.md) · [dual accounts, no gh](project_git_config.md) · [GCM: pin user in URL](reference_gcm_two_github_accounts_pin_username.md) · [status vs diff](reference_git_status_vs_diff_no_head.md) · [no binary check-ins](feedback_no_binary_checkins.md)
- **[Test keys: never warn about exposure or rotation](feedback_test_keys_no_warnings.md)** · **[Profisee 401 body echoes the API key: never print it](reference_profisee_gateway_401_echoes_api_key.md)** · **[Connect SC import echoes Snowflake private key](reference_connect_sc_import_echoes_snowflake_private_key.md)**
- **Connect: NEVER delete an entity Connect didn't create** (see [index_profisee_platform](index_profisee_platform.md)) · [CORPLTR94 local Profisee instances: Gene picks which run; /profisee = 26R3 GA, Matching target 11/05](project_local_two_profisee_installs_required.md)
- **[ai-setup rollout = prof setup reload / prof setup push / prof streams update](feedback_ai_setup_rollout_via_prof.md)** · [ai-setup git flow: work/<change> branch, both clones clean first](project_ai_setup_branch_workflow_2026-10-18.md)
- [memory/ stored LF (text eol=lf) 12/04 so union merges stop doubling MEMORY.md; prof merges -X renormalize; repo-wide = planner L1-L4](reference_memory_union_merge_crlf_doubles_2026-12-04.md)

## Environment
- **[Laptop shell = CORP\agenewe, not genewe](reference_corp_dual_accounts.md)** · [runs Claude elevated by choice](feedback_runs_elevated_by_choice.md) · [Key repos](project_repos.md) · [workspace start](project_workspace_start_convention.md)
- [vNext = SPEEDY, light speed humor](feedback_call_it_speedy_with_speed_humor.md) · [CDP = Common Data Platform, not Chrome DevTools](reference_cdp_is_common_data_platform.md)
- [Seq events also in SQL: logging.tSystemLog (Profisee DB + PROD speedmerchants)](reference_systemlog_table.md)
- **[Lab host access: allow rule ssh -i {LabHostSshKey} (12/09) beats auto-mode blocks; SQL via qm guest exec + container env](reference_lab_host_ssh_allow_rule_2026-12-09.md)**
- [CorpProxMox01 mounts S: share (Azure smshareddrive/sharedfiles) at /mnt/sharedfiles via fstab (12/09)](reference_corpproxmox01_sharedfiles_mount_2026-12-09.md)

## Active work (newest first; full status in each file)
- **[New hardware test 12/09: Connect/CRUD/Matching 1M + Matching 10M x 25R4..26R3 GA + 26R4P; page NewHardwareTest.html; plan docs/lab/2026-12-09-new-hardware-test-plan.md; decisions D1-D11](project_new_hardware_test_campaign_2026-12-09.md)**
- **[ADO 169077 CPTI all workloads on CorpProxMox01: 20 tasks; 1M every pack, 10M Matching only; 26R4P = official pre-release, not 26R4T (12/08)](project_cpti_run_all_workloads_169077_2026-12-08.md)**
- **[NEXT after 26R2 matching: pack docs, C# port of pack generators = Speedy v1 wizard (generate+run, lab pairs only after backups), goal G49, requirements, build plan, NO build (12/07)](project_speedy_pack_run_wizard_2026-12-07.md)**
- **[Lab multi-release 12/06: 3 test sets on 25R4/26R1/26R2, build 25R4 then upgrade forward, CLU last; plan docs/lab/2026-12-06-multi-release-plan.md](project_lab_multi_release_25r4_plan_2026-12-06.md)**
- **[Lab = 7 SQL instances: Profisee, ModelSource and ConnectExport NEVER share one (Gene 12/09); ModelSource DBs READ_ONLY; topology in docs/lab/2026-12-09-six-sql-instances-plan.md + help 81_PackLab](project_lab_six_sql_instances_2026-12-09.md)**
- **[Pack-run wizard G49 + scheduler/upkeep G50 (both frozen): lab pack = all 28 donor workloads inline; step actions G49.T023/T024; $HOME/speedy active file; review prompt given 12/08; check open row patches before editing a req YAML on main; NO build until Gene approves (12/08)](project_speedy_pack_run_wizard_2026-12-07.md)**
- **[Lab rule 12/07: harnesses on newest TestAuto + CrewChief, newest OS + SQL images; save lab state after EVERY run (E:\LabSeeds)](feedback_lab_latest_and_save_after_run_2026-12-07.md)**
- **[Lab multi-release: 1K GREEN on 25R4-26R4T all 3 sets (12/07 21:50); 1M/10M later; plan docs/lab/2026-12-06-multi-release-plan.md](project_lab_multi_release_25r4_plan_2026-12-06.md)**
- **[Lab VM tools 12/08: lab-vm-desktop, lab-fastapp-install (MSI from container), lab-harness-ssms, lab-harness-apps-update (upgrade only), lab-eval-check/rearm; run on all pairs; committed local 1a4c4034+6f4621ae+43425eb9](project_lab_vm_tools_2026-12-08.md)**
- **[Lab VM access: corpproxmox01:<port> forwards lab-access-fwd-* (RDP 339xx, ssh 229xx, SQL 144xx); corp DHCP IPs also direct; Royal TS prompt D:\Tmp\Access.md (12/08)](reference_lab_vm_corp_ips_direct_access_2026-12-08.md)**
- **[Lab VMs = 16 vCPU (8 EPYC cores + SMT, pinned), SQL 160 GB / app 128 GB; IaaS SMVM2/SMVMDB2 = 32 logical (16 cores) Xeon 8370C, 256 GB (12/06)](reference_lab_vs_iaas_hardware_2026-12-06.md)**
- **[Lab CLI = C:\Deploy\CrewChief-Lab\cli (release-aware), NOT C:\Deploy\CrewChief\cli; resume drops --param values (12/06)](reference_lab_cli_is_crewchief_lab_cli_2026-12-06.md)**
- **[Lab releases side by side: lab-release-new / lab-release-switch = stop/start containers, no rebuild; 26R4 = latest build (12/06)](feedback_lab_version_switch_save_first.md)**
- **[Lab harness installs over ssh: SQL setup as SYSTEM task, CrewChief silent service loop, -File stdin hang (12/04)](reference_lab_harness_install_over_ssh_2026-12-04.md)**
- **[CrewChief CLI deploy on SMVMTR1: exclude appsettings.json (DataFolder, pair SecretsFolder) or it is overwritten](reference_crewchief_cli_deploy_keeps_appsettings.md)**
- **[Seed DB under a Profisee container: delete other servers' meta.tSystemCluster rows BEFORE Configure, else "requires a valid license" (12/04)](reference_profisee_seed_cluster_row_container.md)**
- **[Lab pack bases 12/04: connect+matching from empty DB (import model/refdata/strategies), crud = restore (10M stewardship entity) + Configure fixes machine names; save configured pairs](feedback_lab_pack_base_paths_2026-12-04.md)**
- **[Lab Prometheus on every VM (forwards + CORPVM17 scrape), TestAuto node_* queries, then connect/crud/matching 1K on lab pairs 12/03](project_lab_prometheus_and_three_pack_test_2026-12-03.md)**
- **[Matching metric 207s = values missing from PROD domain lists; 1M S2 12/04 failed on a 504 summary read, rows were saved; fixes uncommitted](reference_unified_matching_207_domain_gaps_2026-12-04.md)**
- **[Scorecard page export 12/03: one-sheet Copy/Save page BUILT (uncommitted), all cards ticked by default](project_scorecard_page_export_2026-12-03.md)**
- **[Scorecard Run time view 12/03: approved v2, Batch/Connect/Matching Latency + Connect workflow-run timeline; Stewardship out](project_scorecard_run_time_view_2026-12-03.md)**
- **[Admin group Super Admin after every key set (lab, install, connect, crud, matching, matching-large) 12/03: speed-merchants 4309b178 + 56bd37a8, ai-setup bug branch 3930cb6 + 046abd1](project_admin_group_in_packs_2026-12-03.md)**
- **[Matching index skips records (stamp vs ID order): bug, fixed in matching 28abed1da 11/12, SMVM2 26.4.0 build 9201562ec lacks it; sparse NULLs are data](reference_matching_index_skip_stamp_order_bug_2026-12-02.md)**
- **[Test server 12/01 DECIDED: no TA/CC Linux port; IaaS Windows drives testing until Speedy (v1 parity, dial v2)](project_test_server_linux_speedy_v1_2026-12-01.md)**
- **[CorpProxMox01 lab 12/02: cclab1-5 names via host nginx, LE cert pull, Entra app + CorpProxMox01Lab secrets; pair3 rebuilt on cclab1 12/02 17:19, Entra sign-in reaches Profisee; 12/03 Entra admin + Speed_Merchants GROUP sign-in WORK (groups claim + common-admin-group-set, 3447519a); next AD group for Windows packs; lab runner = C:\Deploy\CrewChief-Lab data + deployed cli](project_lab_names_signin_cert_2026-12-02.md)**
- **[Speedy NU1900 11/30: not a build failure; fix = NuGet.config auditSources nuget.org (G30.T004 in G41); feed credential FIXED 12/04 (user NuGet.Config env-ref)](project_speedy_nu1900_auditsources_2026-11-30.md)**
- [Speedy owner answers 11/29: lab gates schedule (G15.G08 on CorpProxMox01 later), fleet-safe flag, Shuffle, perf cost per VM](project_speedy_owner_answers_2026-11-29_gates_stepsearch.md)
- **[Connect + common pack generators moved into speed-merchants CrewChief/packs/tools/generators 11/25 (0ea86a68)](project_pack_generators_in_speed_merchants_2026-11-25.md)**
- **[CrewChief ssh + WindowsContainer + SqlContainer steps 11/25: live Logs/WaitHealthy/Verify pass (a99164a8); Connect lane d6392079 + Providers fd44bd51; pair CrewChief C:/Deploy/CrewChief-Pair waits on Gene secrets](project_crewchief_container_steps_2026-11-25.md)**
- **[Profisee container: configure only on DB CREATE (reconfigure on existing DB blanks ClientId/ClusterId/S2S key, 11/27); pin --hostname; file repo account](reference_profisee_container_hostname_binding.md)**
- [WS2025 VMs: always newest eval ISO in S:\ISOs](feedback_ws2025_eval_iso_latest.md)
- **[Always keep PowerShell 7 current on every Windows box (newest MSI release; 7.6.10 LTS 12/04); 5.1-only harness broke health waits](feedback_keep_powershell_current.md)**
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
- **[Red is red: fix the check, never explain a false red away; building blocks declare caller values in 'inputs'](feedback_red_is_red_declared_inputs.md)**
- **[Each pack own ModelSource<Pack> DB, name only from <family>/databases:ModelSourceDB (SQL, service configs, TestAuto)](feedback_pack_own_source_database.md)**
- **[Tags used on workflows (incl. AUTO: IDs) must exist in TestAutoTags](feedback_tags_must_exist_in_testautotags.md)**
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

- [Older active work, Oct to early Nov 2026](index_older_active_work.md)