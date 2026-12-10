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
- **[NO changes to IaaS boxes (SMVMTR1-3 data, SMVM/SMVMDB 1-3) from 12/06; lab harnesses + pairs only](feedback_no_iaas_changes_lab_only_2026-12-06.md)**
- [Kit proposals: stage doc in D:\Laptop, planner reads it and files kit inbox in order; keep the prompt short](feedback_kit_proposals_via_planner.md)
- **[SMVMTR1 can't read Q:; stage files in \\SMVMTR1\d$\Laptop and use D:\Laptop paths in prompts](reference_smvmtr1_staging_d_laptop.md)**
- [git pull --ff-only before tasks; read SMVMTR1 .streams by UNC (safe.directory=*)](feedback_git_pull_before_tasks_smvmtr1_read_ok.md)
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
