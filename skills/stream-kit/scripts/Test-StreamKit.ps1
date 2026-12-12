# End-to-end self-test of the stream kit scripts against a throwaway git repo (created under -Scratch, removed at the
# end together with its worktrees). Exercises the real scripts, real git and real processes; nothing is mocked.
# Prints PASS/FAIL per case and exits non-zero when any case fails.
param([string] $Scratch = (Join-Path ([IO.Path]::GetTempPath()) "streamkit-test-$PID"))
$ErrorActionPreference = 'Stop'
$S = $PSScriptRoot
# The watchdog sweeps the HOST temp folder, so every watchdog run in a self-test is pointed at scratch instead:
# a self-test must never delete a file outside its own scratch (kit item IN-20260929144007-b69a).
$env:STREAM_TEMP_ROOT = Join-Path $Scratch 'hosttemp'
$env:STREAM_SCRATCH_TOP_ROOT = Join-Path $Scratch 'scratchtop-harness'   # the {ScratchRoot} top-level sweep, kept in scratch too
$env:STREAM_WORKTREE_ROOT = Join-Path $Scratch 'wtroot'   # the profile WorktreesRoot stand-in: no host folder is touched
$env:STREAM_SCRATCH_ROOT = Join-Path $Scratch 'streamscratch'   # the {ScratchRoot}\streams stand-in
# This suite lays a worktree down and reaps it in the same second, so the watchdog's 10-minute quiet period would
# hold every case. The quiet period itself is covered by Test-StreamKitRecovery.ps1 case 43.
$env:STREAM_REAP_QUIET_MINUTES = '0'
$env:STREAM_RUNNER_START_JITTER_SECONDS = '0'   # no random start wait for the runner cases
New-Item -ItemType Directory -Path $env:STREAM_TEMP_ROOT -Force | Out-Null
# Integrate-Patch commits and pushes only where the machine profile's Git policy allows it, so every fixture repo gets
# a row in a fixture profile under scratch (AI_MACHINE_CONFIG, the profile module's one input). The Git policy table is
# the file's last table, so a granted row is simply appended to it.
$prevMachineConfig = $env:AI_MACHINE_CONFIG
$env:AI_MACHINE_CONFIG = Join-Path $Scratch 'ProfileMachineConfig.md'
New-Item -ItemType Directory -Path $Scratch -Force | Out-Null
Set-Content -Path $env:AI_MACHINE_CONFIG -Encoding utf8 -Value @"
| Key | Value |
|---|---|
| ScratchRoot | $Scratch |

## Git policy

| Repo | Commit | Push | Worktrees | Note |
|---|---|---|---|---|
"@
Import-Module (Join-Path $S '..\..\..\lib\MachineConfig.psm1') -Force -DisableNameChecking
function Grant-GitPolicy([string] $repo, [string] $commit = 'yes', [string] $push = 'yes') {
    Add-Content -Path $env:AI_MACHINE_CONFIG -Encoding utf8 -Value "| $(Get-AIRepoRoot -Path $repo) | $commit | $push | $commit | fixture |"
}
$fails = 0
function Case([string] $name, [bool] $ok, [string] $detail = '') {
    if ($ok) { "PASS $name" } else { "FAIL $name $detail"; $script:fails++ }
}
function J($repo) { Get-Content -Raw (Join-Path $repo '.streams\tasks.json') | ConvertFrom-Json -AsHashtable -DateKind String -Depth 50 }
function T($repo, $id) { (J $repo).tasks | Where-Object { $_.id -eq $id } }
function Grader([string] $path, [string] $file, [string] $needle) {
    Set-Content -Path $path -Encoding utf8 -Value @"
param([string]`$Root)
`$f = Join-Path `$Root '$file'
if ((Test-Path `$f) -and ((Get-Content -Raw `$f) -match '$needle')) { 'PASS C1'; exit 0 } else { 'FAIL C1: $file lacks $needle'; exit 1 }
"@
}

$repo = Join-Path $Scratch 'repo'; $wtRoot = Join-Path $Scratch 'wt'
New-Item -ItemType Directory -Path $repo -Force | Out-Null
try {
    git -C $repo init -q -b main; git -C $repo config user.email t@t; git -C $repo config user.name t; Grant-GitPolicy $repo
    Set-Content (Join-Path $repo 'a.txt') 'a0'; Set-Content (Join-Path $repo 'b.txt') 'b0'; Set-Content (Join-Path $repo 'c.txt') 'c0'
    git -C $repo add -A; git -C $repo commit -q -m base
    # owner's uncommitted work in the main tree must travel into every worktree
    Set-Content (Join-Path $repo 'a.txt') 'a0 dirty'
    Set-Content (Join-Path $repo 'new-untracked.txt') 'u'

    $r = & "$S\Init-Streams.ps1" -Repo $repo
    Case 'init creates tasks.json' (Test-Path (Join-Path $repo '.streams\tasks.json'))
    Case 'init excludes .streams' ((Get-Content (Join-Path $repo '.git\info\exclude')) -contains '.streams/')
    & "$S\Init-Streams.ps1" -Repo $repo | Out-Null
    Case 'init is idempotent' (@((Get-Content (Join-Path $repo '.git\info\exclude')) | Where-Object { $_ -eq '.streams/' }).Count -eq 1)

    # plan: T1 (a.txt) -> T2 (b.txt) depends on T1; T3 (c.txt) independent; integration task
    $plan = @{
        groups = @(@{ id = 'G1'; name = 'Test'; state = 'released'; scope = @{ include = @('FEAT-X') }; origin = 'plan' })
        tasks  = @(
            @{ id = 'G1.T1'; group = 'G1'; title = 'a'; why = @('AC-1'); kind = 'code'; writeSet = @('a.txt'); dependsOn = @(); estMinutes = 30 }
            @{ id = 'G1.T2'; group = 'G1'; title = 'b'; why = @('AC-2'); kind = 'code'; writeSet = @('b.txt'); dependsOn = @('G1.T1'); estMinutes = 30 }
            @{ id = 'G1.T3'; group = 'G1'; title = 'c'; why = @('AC-3'); kind = 'code'; writeSet = @('c.txt'); dependsOn = @(); estMinutes = 20 }
            @{ id = 'G1.T9'; group = 'G1'; title = 'suites'; why = @('AC-1'); kind = 'integration'; writeSet = @(); dependsOn = @('G1.T2', 'G1.T3'); estMinutes = 25 }
        ) }
    $pf = Join-Path $Scratch 'plan.json'; $plan | ConvertTo-Json -Depth 10 | Set-Content $pf
    & "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $pf | Out-Null
    Case 'plan adds 4 planned tasks' (@((J $repo).tasks | Where-Object { $_.state -eq 'planned' }).Count -eq 4)

    $bad = @{ tasks = @(@{ id = 'G1.T4'; group = 'G1'; title = 'x'; why = @('AC-9'); kind = 'code'; writeSet = @('a.txt'); estMinutes = 5 }) }
    $bf = Join-Path $Scratch 'bad.json'; $bad | ConvertTo-Json -Depth 10 | Set-Content $bf
    $out = & "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $bf
    Case 'plan refuses overlapping write set' ($LASTEXITCODE -eq 2 -and ($out -join ' ') -match 'overlaps G1.T1')
    $nowhy = @{ tasks = @(@{ id = 'G1.T5'; group = 'G1'; title = 'x'; why = @(); kind = 'code'; writeSet = @('z.txt'); estMinutes = 5 }) }
    $nf = Join-Path $Scratch 'nowhy.json'; $nowhy | ConvertTo-Json -Depth 10 | Set-Content $nf
    & "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $nf | Out-Null
    Case 'plan refuses task without why' ($LASTEXITCODE -eq 2)
    $noest = @{ tasks = @(@{ id = 'G1.T6'; group = 'G1'; title = 'x'; why = @('AC-9'); kind = 'code'; writeSet = @('y.txt'); estimate = 90 }) }
    $ef = Join-Path $Scratch 'noest.json'; $noest | ConvertTo-Json -Depth 10 | Set-Content $ef
    $out = & "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $ef
    Case 'plan refuses work row without estMinutes' ($LASTEXITCODE -eq 2 -and ($out -join ' ') -match 'G1.T6: no estMinutes.*key estimate' -and -not (@((J $repo).tasks | Where-Object { $_.id -eq 'G1.T6' }).Count))
    $badkind = @{ tasks = @(@{ id = 'G1.T6K'; group = 'G1'; title = 'x'; why = @('AC-9'); kind = 'tests'; writeSet = @('yk.txt'); dependsOn = @(); estMinutes = 5 }) }
    $kf = Join-Path $Scratch 'badkind.json'; $badkind | ConvertTo-Json -Depth 10 | Set-Content $kf
    $out = & "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $kf
    Case 'plan refuses a kind no claim takes' ($LASTEXITCODE -eq 2 -and ($out -join ' ') -match "G1.T6K: BAD-KIND 'tests'" -and -not (@((J $repo).tasks | Where-Object { $_.id -eq 'G1.T6K' }).Count))
    $nTasksBefore = @((J $repo).tasks).Count
    $badid = @{ tasks = @(@{ id = ''; group = 'G1'; title = ': x'; why = @('AC-9'); kind = 'code'; writeSet = @('yid.txt'); dependsOn = @(); estMinutes = 5 }, @{ id = 'G1 .T6I'; group = 'G1'; title = 'y'; why = @('AC-9'); kind = 'code'; writeSet = @('yid2.txt'); dependsOn = @(); estMinutes = 5 }) }
    $idf = Join-Path $Scratch 'badid.json'; $badid | ConvertTo-Json -Depth 10 | Set-Content $idf
    $out = & "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $idf
    Case 'plan refuses an empty or malformed id' ($LASTEXITCODE -eq 2 -and ($out -join ' ') -match "BAD-ID '' " -and ($out -join ' ') -match "BAD-ID 'G1 \.T6I'" -and @((J $repo).tasks).Count -eq $nTasksBefore) ($out -join ' | ')
    $doc0 = Get-Content -Raw (Join-Path $repo '.streams\tasks.json')
    $dk = $doc0 | ConvertFrom-Json -AsHashtable -Depth 50; $rk = @($dk.tasks | Where-Object { $_.id -eq 'G1.T3' })[0] | ConvertTo-Json -Depth 50 | ConvertFrom-Json -AsHashtable -Depth 50
    $rk['id'] = 'G1.T7K'; $rk['writeSet'] = @('yk.txt'); $rk['kind'] = 'tests'; $rk['dependsOn'] = @(); $dk.tasks += $rk
    $dk | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $repo '.streams\tasks.json')
    $kb = @(& "$S\Revise-Task.ps1" -Repo $repo -Session plan-1 -Task G1.T7K -Kind tests2); $kbx = $LASTEXITCODE
    $kg = @(& "$S\Revise-Task.ps1" -Repo $repo -Session plan-1 -Task G1.T7K -Kind code); $kgx = $LASTEXITCODE
    $kr = (T $repo 'G1.T7K')
    Case 'plan revise corrects a kind no claim takes' ($kbx -eq 2 -and ($kb -join ' ') -match 'BAD-KIND G1.T7K' -and $kgx -eq 0 -and $kr.kind -eq 'code' -and $kr.state -eq 'planned') (($kb + $kg) -join ' | ')
    Set-Content -NoNewline -LiteralPath (Join-Path $repo '.streams\tasks.json') -Value $doc0
    $cg = @{ groups = @(@{ id = 'G1X'; name = 'Closed'; state = 'closed'; origin = 'plan' }); tasks = @(@{ id = 'G1X.T1'; group = 'G1X'; title = 'x'; why = @('AC-9'); kind = 'code'; writeSet = @('cg.txt'); dependsOn = @(); estMinutes = 5 }) }
    $cgf = Join-Path $Scratch 'closedgrp.json'; $cg | ConvertTo-Json -Depth 10 | Set-Content $cgf
    $cgo = @(& "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $cgf); $cgx = $LASTEXITCODE
    $doc1 = Get-Content -Raw (Join-Path $repo '.streams\tasks.json')
    $dc = $doc1 | ConvertFrom-Json -AsHashtable -Depth 50; $dc.groups += [ordered]@{ id = 'G1Y'; name = 'Done'; state = 'closed'; origin = 'plan' }
    $dc | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $repo '.streams\tasks.json')
    @{ tasks = @(@{ id = 'G1Y.T1'; group = 'G1Y'; title = 'y'; why = @('AC-9'); kind = 'code'; writeSet = @('cy.txt'); dependsOn = @(); estMinutes = 5 }) } | ConvertTo-Json -Depth 10 | Set-Content $cgf
    $cyo = @(& "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $cgf); $cyx = $LASTEXITCODE
    @{ groups = @(@{ id = 'G1Y'; state = 'released' }); tasks = @(@{ id = 'G1Y.T2'; group = 'G1Y'; title = 'y2'; why = @('AC-9'); kind = 'code'; writeSet = @('cy2.txt'); dependsOn = @(); estMinutes = 5 }) } | ConvertTo-Json -Depth 10 | Set-Content $cgf
    $cro = @(& "$S\Add-Tasks.ps1" -Repo $repo -Role plan -Session plan-1 -File $cgf); $crx = $LASTEXITCODE
    $cids = @((J $repo).tasks | ForEach-Object { $_.id })
    Case 'plan refuses a new row in a closed group (board or batch), allows it when the batch reopens the group' (
        $cgx -eq 2 -and ($cgo -join ' ') -match 'G1X.T1: GROUP-CLOSED G1X' -and $cyx -eq 2 -and ($cyo -join ' ') -match 'G1Y.T1: GROUP-CLOSED G1Y' -and
        $crx -eq 0 -and 'G1Y.T2' -in $cids -and 'G1X.T1' -notin $cids -and 'G1Y.T1' -notin $cids) (($cgo + $cyo + $cro) -join ' | ')
    Set-Content -NoNewline -LiteralPath (Join-Path $repo '.streams\tasks.json') -Value $doc1
    $d0 = $doc0 | ConvertFrom-Json -AsHashtable -Depth 50; $src = @($d0.tasks | Where-Object { $_.id -eq 'G1.T3' })[0]; $row = $src | ConvertTo-Json -Depth 50 | ConvertFrom-Json -AsHashtable -Depth 50; $row['id'] = 'G1.T7'; $row['writeSet'] = @('y.txt'); [void]$row.Remove('estMinutes'); $d0.tasks += $row
    $d0 | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $repo '.streams\tasks.json')
    try { $sj = & "$S\Get-StreamStatus.ps1" -Repo $repo -Json 2>&1 } catch { $sj = "THREW $_"; $global:LASTEXITCODE = 1 }
    $sjOk = $LASTEXITCODE -eq 0 -and (($sj -join "`n") -notmatch 'cannot be found')
    Set-Content -NoNewline -LiteralPath (Join-Path $repo '.streams\tasks.json') -Value $doc0
    Case 'status reads a row with no estMinutes as 0' $sjOk

    # author: critical path first (T1 heads the 30+30+25 chain), parallel claims never collide
    $jobs = 1..3 | ForEach-Object { $n = $_; Start-Job -ScriptBlock { param($s, $r, $n) & "$s\Claim-Task.ps1" -Repo $r -Role author -Session "author-x-$n" } -ArgumentList $S, $repo, $n }
    $claims = $jobs | Wait-Job | Receive-Job; $jobs | Remove-Job
    $got = @($claims | Where-Object { $_ -ne 'NONE' } | ForEach-Object { ($_ | ConvertFrom-Json).id })
    Case 'parallel author claims are distinct' ($got.Count -eq 3 -and @($got | Sort-Object -Unique).Count -eq 3) ($got -join ',')
    $kc0 = [string] (T $repo $got[0]).kind
    $kc = @(& "$S\Revise-Task.ps1" -Repo $repo -Session plan-1 -Task $got[0] -Kind $(if ($kc0 -eq 'docs') { 'code' } else { 'docs' })); $kcx = $LASTEXITCODE
    Case 'plan revise refuses a kind change on a claimed row' ($kcx -eq 2 -and ($kc -join ' ') -match "KIND-CLAIMED $([regex]::Escape($got[0]))" -and [string] (T $repo $got[0]).kind -eq $kc0) ($kc -join ' | ')
    $holder = { param($id) (T $repo $id).claim.session }
    foreach ($id in 'G1.T1', 'G1.T2', 'G1.T3') {
        $sess = & $holder $id
        $g = Join-Path $repo ".streams\graders\$id.ps1"
        $file = @{ 'G1.T1' = 'a.txt'; 'G1.T2' = 'b.txt'; 'G1.T3' = 'c.txt' }[$id]
        Grader $g $file "DONE-$id"
        Set-Content (Join-Path $repo ".streams\tickets\$id.md") "ticket $id"
        & "$S\Update-Task.ps1" -Repo $repo -Task $id -Role author -Session $sess -Artifacts @{ ticket = ".streams\tickets\$id.md"; grader = ".streams\graders\$id.ps1" } | Out-Null
        & "$S\Invoke-Grader.ps1" -Repo $repo -Task $id -Root $repo -Label red -ExpectRed | Out-Null
        Case "RED check $id" ($LASTEXITCODE -eq 0)
        & "$S\Update-Task.ps1" -Repo $repo -Task $id -Role author -Session $sess -To ticketed -Release -Note 'ticketed' | Out-Null
    }
    & "$S\Update-Task.ps1" -Repo $repo -Task 'G1.T1' -Role author -Session 'author-other' -Beat | Out-Null
    Case 'foreign session gets CLAIM-LOST' ($LASTEXITCODE -eq 3)

    # build: T2 waits on T1; T1 and T3 are buildable
    $b1 = & "$S\Claim-Task.ps1" -Repo $repo -Role build -Session build-1 | ConvertFrom-Json
    $b2 = & "$S\Claim-Task.ps1" -Repo $repo -Role build -Session build-2 | ConvertFrom-Json
    $b3 = & "$S\Claim-Task.ps1" -Repo $repo -Role build -Session build-3
    Case 'build claims T1 first (critical path)' ($b1.id -eq 'G1.T1') $b1.id
    Case 'build claims T3 second' ($b2.id -eq 'G1.T3') $b2.id
    Case 'T2 not claimable before T1 built' ($b3 -eq 'NONE') "$b3"

    $wt1 = & "$S\New-TaskWorktree.ps1" -Repo $repo -Task G1.T1 -Session build-1 -WorktreeRoot $wtRoot | Select-Object -Last 1
    Case 'worktree carries dirty main diff' ((Get-Content (Join-Path $wt1 'a.txt') -Raw) -match 'dirty')
    Case 'worktree carries untracked file' (Test-Path (Join-Path $wt1 'new-untracked.txt'))
    Case 'worktree has no .streams' (-not (Test-Path (Join-Path $wt1 '.streams')))
    Case 'no branch created' (@(git -C $repo branch --format '%(refname:short)').Count -eq 1)
    Set-Content (Join-Path $wt1 'a.txt') 'a0 dirty DONE-G1.T1'
    Set-Content (Join-Path $wt1 'b.txt') 'leak'
    $x = & "$S\Export-TaskPatch.ps1" -Repo $repo -Task G1.T1 -Worktree $wt1
    Case 'export refuses write-set leak' ($LASTEXITCODE -eq 2 -and ($x -join ' ') -match 'OUTSIDE b.txt')
    git -C $wt1 checkout -q -- b.txt
    # a new write-set file under a gitignored path is exported, not EMPTY (kit item IN-20261021161037-c006)
    $exIgn = Join-Path (git -C $repo rev-parse --git-common-dir) 'info\exclude'
    if (-not [IO.Path]::IsPathRooted($exIgn)) { $exIgn = Join-Path $repo $exIgn }
    $exIgnOld = if (Test-Path $exIgn) { Get-Content -Raw $exIgn } else { '' }
    New-Item -ItemType Directory -Force (Split-Path $exIgn) | Out-Null
    Add-Content $exIgn "`nign-dir/"
    New-Item -ItemType Directory -Force (Join-Path $wt1 'ign-dir') | Out-Null
    Set-Content (Join-Path $wt1 'ign-dir\note.md') 'ignored note'
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T1 -Role build -Session build-1 -AddWriteSet 'ign-dir/note.md' | Out-Null
    $ignPatch = Join-Path $repo '.streams\ign-test.patch'
    $x = & "$S\Export-TaskPatch.ps1" -Repo $repo -Task G1.T1 -Worktree $wt1 -OutFile $ignPatch
    Case 'export carries ignored write-set file' ($LASTEXITCODE -eq 0 -and ($x -join ' ') -match 'IN ign-dir/note.md' -and (Get-Content -Raw $ignPatch) -match 'ignored note') ($x -join ' ')
    git -C $wt1 rm -q --cached -- ign-dir/note.md
    Remove-Item -Recurse -Force (Join-Path $wt1 'ign-dir'), $ignPatch
    # an EXISTING write-set file under a gitignored path on main is laid into the base and staged (kit item IN-20261021163758-c162)
    Add-Content $exIgn "`nign-base/"
    New-Item -ItemType Directory -Force (Join-Path $repo 'ign-base') | Out-Null
    Set-Content (Join-Path $repo 'ign-base\keep.md') 'main ignored'
    $ibWt = Join-Path $wtRoot 'ign-base-wt'
    git -C $repo worktree add -q --detach $ibWt HEAD
    $ibOut = @(pwsh -NoProfile -Command ". '$S\lib\Streams.ps1'; Add-IgnoredWriteSetBase '$repo' '$ibWt' @('ign-base/keep.md', 'a.txt', 'ign-base/*.md', 'ign-base/')")
    $ibStaged = @(git -C $ibWt diff --cached --name-only)
    Case 'base carries ignored write-set file, staged' (($ibOut -join ',') -eq 'ign-base/keep.md' -and (Test-Path (Join-Path $ibWt 'ign-base\keep.md')) -and ($ibStaged -contains 'ign-base/keep.md')) "out=$($ibOut -join ',') staged=$($ibStaged -join ',')"
    # a .streams write-set file (ignored kit state) is never copied or staged into a worktree (kit item IN-20261127172457-259e)
    New-Item -ItemType Directory -Force (Join-Path $repo '.streams\checks') | Out-Null
    Set-Content (Join-Path $repo '.streams\checks\ks.ps1') 'kit state'
    $ksOut = @(pwsh -NoProfile -Command ". '$S\lib\Streams.ps1'; Add-IgnoredWriteSetBase '$repo' '$ibWt' @('.streams/checks/ks.ps1')")
    $ksStaged = @(git -C $ibWt diff --cached --name-only)
    Case 'base never stages a .streams write-set file' (-not ($ksOut -join '') -and -not (Test-Path (Join-Path $ibWt '.streams\checks\ks.ps1')) -and -not ($ksStaged -match '^\.streams/')) "out=$($ksOut -join ',') staged=$($ksStaged -join ',')"
    Remove-Item -Force (Join-Path $repo '.streams\checks\ks.ps1')
    git -C $repo worktree remove --force $ibWt
    Remove-Item -Recurse -Force (Join-Path $repo 'ign-base')
    [IO.File]::WriteAllText($exIgn, $exIgnOld)
    # auto-accepted widening: refused onto an unordered open task's file (T3; T2 depends on T1, so b.txt would be
    # allowed), refused to a foreign session, else added and logged
    $x = & "$S\Update-Task.ps1" -Repo $repo -Task G1.T1 -Role build -Session build-1 -AddWriteSet 'c.txt'
    Case 'widen refuses overlap with unordered open task' ($LASTEXITCODE -eq 7 -and ($x -join ' ') -match 'c.txt overlaps G1.T3') ($x -join ' ')
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T1 -Role build -Session build-2 -AddWriteSet 'e.txt' | Out-Null
    Case 'widen by foreign session gets CLAIM-LOST' ($LASTEXITCODE -eq 3)
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T1 -Role build -Session build-1 -AddWriteSet 'e.txt' -Note 'needs e' | Out-Null
    Case 'widen adds path and logs decision' ($LASTEXITCODE -eq 0 -and (@((T $repo 'G1.T1').writeSet) -contains 'e.txt') -and ((Get-Content -Raw (Join-Path $repo '.streams\decisions.md')) -match 'G1.T1 write set widened')) ("exit $LASTEXITCODE ws=$(@((T $repo 'G1.T1').writeSet) -join ',')")
    $x = & "$S\Export-TaskPatch.ps1" -Repo $repo -Task G1.T1 -Worktree $wt1
    Case 'export writes patch' ($LASTEXITCODE -eq 0 -and (Test-Path (Join-Path $repo '.streams\patches\G1.T1.patch')))
    & "$S\Invoke-Grader.ps1" -Repo $repo -Task G1.T1 -Root $wt1 -Label wt | Out-Null
    Case 'grader passes in worktree' ($LASTEXITCODE -eq 0)
    Case 'main tree untouched by build' ((Get-Content (Join-Path $repo 'a.txt') -Raw) -notmatch 'DONE')
    $ledPath = Join-Path $repo '.streams\owner\worktrees.md'
    $ledBefore = [IO.File]::ReadAllBytes($ledPath)
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T1 -Role build -Session build-1 -To built -Release -Artifacts @{ patch = '.streams\patches\G1.T1.patch'; verdict = 'PASS' } | Out-Null
    # the hand-off writes the builder's ledger line itself, appended whole, so no builder edits the ledger by hand
    $ledAfter = [IO.File]::ReadAllBytes($ledPath)
    $ledPrefix = $ledAfter.Length -gt $ledBefore.Length -and [Linq.Enumerable]::SequenceEqual([byte[]] $ledBefore, [byte[]] ($ledAfter[0..($ledBefore.Length - 1)]))
    $ledLast = @(Get-Content $ledPath)[-1]
    Case 'built hand-off appends the ledger built line, earlier bytes kept' ($ledPrefix -and $ledLast -match ('^- G1\.T1 \| ' + [regex]::Escape($wt1) + ' \| \d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ \| built$')) "prefix=$ledPrefix last=$ledLast"

    # T2 now claimable and its worktree includes T1's built-not-integrated patch
    $b4 = & "$S\Claim-Task.ps1" -Repo $repo -Role build -Session build-4 | ConvertFrom-Json
    Case 'T2 claimable after T1 built' ($b4.id -eq 'G1.T2')
    $wt2 = & "$S\New-TaskWorktree.ps1" -Repo $repo -Task G1.T2 -Session build-4 -WorktreeRoot $wtRoot | Select-Object -Last 1
    Case 'dependency patch in T2 base' ((Get-Content (Join-Path $wt2 'a.txt') -Raw) -match 'DONE-G1.T1')
    Set-Content (Join-Path $wt2 'b.txt') 'b0 DONE-G1.T2'
    $x = & "$S\Export-TaskPatch.ps1" -Repo $repo -Task G1.T2 -Worktree $wt2
    Case 'T2 patch holds only b.txt' (($x -join ' ') -match 'IN b.txt' -and ($x -join ' ') -notmatch 'IN a.txt')
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T2 -Role build -Session build-4 -To built -Release -Artifacts @{ patch = '.streams\patches\G1.T2.patch'; verdict = 'PASS' } | Out-Null

    # integrate: single integrator, dependency order
    & "$S\Enter-Integrator.ps1" -Repo $repo -Session integ-1 | Out-Null; $e1 = $LASTEXITCODE
    & "$S\Enter-Integrator.ps1" -Repo $repo -Session integ-2 | Out-Null; $e2 = $LASTEXITCODE
    Case 'one integrator per repo' ($e1 -eq 0 -and $e2 -eq 5)
    $i1 = & "$S\Integrate-Patch.ps1" -Repo $repo -Session integ-1
    Case 'integrates T1 first' ($i1[0] -eq 'INTEGRATED G1.T1' -and $i1[1] -like 'COMMITTED G1.T1 *') ($i1 -join ' | ')
    # Phase 0 of owner request IN-20261106154815-b0f8: one TIMING line per drain step, kept out of the outcome lines.
    $tm1 = @(Get-Content (Join-Path $repo '.streams\logs\integrate-timing.log') -ErrorAction SilentlyContinue | Where-Object { $_ -match ' TIMING G1\.T1 ' })
    $tmSteps = @($tm1 | ForEach-Object { if ($_ -match ' TIMING G1\.T1 (\S+) [\d.]+s') { $Matches[1] } })
    Case 'integrate timing: check, baseline-census, apply, grader and commit lines logged; none in the outcome lines' (($tmSteps -join ',') -eq 'check,baseline-census,apply,grader,commit' -and -not @($i1 | Where-Object { "$_" -like 'TIMING *' }).Count) (($tm1 -join ' | ') + ' :: ' + ($i1 -join ' | '))
    Case 'main tree has T1 and kept dirty work' ((Get-Content (Join-Path $repo 'a.txt') -Raw) -match 'a0 dirty DONE-G1.T1')
    $c1 = @(git -C $repo show --name-only --format='%s' HEAD) | Where-Object { $_ }
    Case 'T1 commit holds only its patch paths' ($c1[0] -like 'G1.T1:*' -and ((@($c1 | Select-Object -Skip 1)) -join ',') -eq 'a.txt') ($c1 -join ',')
    # a patch file under a gitignored path is committed with the rest, not refused by git add (kit item IN-20261021161717-670f)
    $exIgn2 = Join-Path (git -C $repo rev-parse --git-common-dir) 'info\exclude'
    if (-not [IO.Path]::IsPathRooted($exIgn2)) { $exIgn2 = Join-Path $repo $exIgn2 }
    $exIgn2Old = if (Test-Path $exIgn2) { Get-Content -Raw $exIgn2 } else { '' }
    Add-Content $exIgn2 "`nign2/"
    $t2Patch = Join-Path $repo '.streams\patches\G1.T2.patch'
    [IO.File]::AppendAllText($t2Patch, "diff --git a/ign2/n.md b/ign2/n.md`nnew file mode 100644`n--- /dev/null`n+++ b/ign2/n.md`n@@ -0,0 +1 @@`n+ignored audit note`n")
    [IO.File]::AppendAllText($t2Patch, "diff --git a/.streams/checks/kitx.py b/.streams/checks/kitx.py`nnew file mode 100644`n--- /dev/null`n+++ b/.streams/checks/kitx.py`n@@ -0,0 +1 @@`n+row check`n")
    $i2 = & "$S\Integrate-Patch.ps1" -Repo $repo -Session integ-1
    Case 'integrates T2 next' ($i2[0] -eq 'INTEGRATED G1.T2' -and $i2[1] -like 'COMMITTED G1.T2 *') ($i2 -join ' | ')
    Case 'T2 commit holds its gitignored patch file' (@(git -C $repo show --name-only --format= HEAD) -contains 'ign2/n.md') (@(git -C $repo show --name-only --format= HEAD) -join ',')
    # a patch path under .streams (a row check) is applied on main but never committed or pushed (kit item IN-20261127135350-7e35)
    Case 'T2 commit leaves out its .streams patch file, which main still holds' ((@(git -C $repo show --name-only --format= HEAD) -notcontains '.streams/checks/kitx.py') -and (Test-Path (Join-Path $repo '.streams\checks\kitx.py'))) (@(git -C $repo show --name-only --format= HEAD) -join ',')
    [IO.File]::WriteAllText($exIgn2, $exIgn2Old)

    # rebase bounce: T3 built against old c.txt, then the owner edits c.txt in the main tree
    $wt3 = & "$S\New-TaskWorktree.ps1" -Repo $repo -Task G1.T3 -Session build-2 -WorktreeRoot $wtRoot | Select-Object -Last 1
    Set-Content (Join-Path $wt3 'c.txt') 'c0 DONE-G1.T3'
    & "$S\Export-TaskPatch.ps1" -Repo $repo -Task G1.T3 -Worktree $wt3 | Out-Null
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T3 -Role build -Session build-2 -To built -Release -Artifacts @{ patch = '.streams\patches\G1.T3.patch' } | Out-Null
    Set-Content (Join-Path $repo 'c.txt') 'owner rewrote c'
    $before = Get-Content -Raw (Join-Path $repo 'c.txt')
    $i3 = & "$S\Integrate-Patch.ps1" -Repo $repo -Session integ-1
    Case 'moved base bounces to rebase' ($i3 -eq 'REBASE G1.T3' -and (T $repo 'G1.T3').state -eq 'ticketed') "$i3"
    Case 'bounced patch left main tree alone' ((Get-Content -Raw (Join-Path $repo 'c.txt')) -eq $before)

    # grader red on main: patch reversed
    Set-Content (Join-Path $repo 'c.txt') 'c0'
    $b5 = & "$S\Claim-Task.ps1" -Repo $repo -Role build -Session build-5 | ConvertFrom-Json
    $wt5 = & "$S\New-TaskWorktree.ps1" -Repo $repo -Task G1.T3 -Session build-5 -WorktreeRoot $wtRoot | Select-Object -Last 1
    Set-Content (Join-Path $wt5 'c.txt') 'c0 wrong'
    & "$S\Export-TaskPatch.ps1" -Repo $repo -Task G1.T3 -Worktree $wt5 | Out-Null
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T3 -Role build -Session build-5 -To built -Release -Artifacts @{ patch = '.streams\patches\G1.T3.patch' } | Out-Null
    $i4 = & "$S\Integrate-Patch.ps1" -Repo $repo -Session integ-1
    Case 'red grader on main reverses patch' ($i4 -eq 'REVERSED G1.T3' -and (Get-Content -Raw (Join-Path $repo 'c.txt')).Trim() -eq 'c0') "$i4"
    Case 'worktree names do not collide' ($wt5 -like '*G1.T3-2')

    # watchdog: stale build claim goes back to ticketed; fresh claim untouched
    $b6 = & "$S\Claim-Task.ps1" -Repo $repo -Role build -Session build-6 | ConvertFrom-Json
    $doc = J $repo; $t = $doc.tasks | Where-Object { $_.id -eq 'G1.T3' }; $t.claim.beat = (Get-Date).ToUniversalTime().AddMinutes(-50).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $doc | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $repo '.streams\tasks.json')
    $w = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'watchdog breaks stale build claim' (($w -join ' ') -match 'BROKE G1.T3' -and (T $repo 'G1.T3').state -eq 'ticketed' -and -not (T $repo 'G1.T3').claim) ($w -join ' ')
    $w2 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'watchdog quiet when nothing stale' (@($w2) -contains 'QUIET') "$w2"

    # A holder's progress -Note without -Beat is proof of life: its claim must survive the watchdog (kit item
    # IN-20261113063833-e81c, G26.T331 lost a near-finished build this way).
    $b7 = & "$S\Claim-Task.ps1" -Repo $repo -Role build -Session build-7 -Task G1.T3 | ConvertFrom-Json
    $doc = J $repo; $t = $doc.tasks | Where-Object { $_.id -eq 'G1.T3' }; $t.claim.beat = (Get-Date).ToUniversalTime().AddMinutes(-50).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $doc | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $repo '.streams\tasks.json')
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T3 -Role build -Session build-7 -Note 'done so far: A1' | Out-Null
    $w7 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'holder note without -Beat keeps the build claim' ($b7.id -eq 'G1.T3' -and ($w7 -join ' ') -notmatch 'BROKE G1.T3' -and (T $repo 'G1.T3').claim.session -eq 'build-7') ($w7 -join ' ')
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T3 -Role build -Session build-7 -To ticketed -Release -Note 'test cleanup' | Out-Null
    Case 'holder note case cleans up' ((T $repo 'G1.T3').state -eq 'ticketed' -and -not (T $repo 'G1.T3').claim)

    # A 'running' run record whose process is gone is marked abandoned on the watchdog pass, not only when the next run
    # starts: run-G17-10 read 'running' on the test page for 6 h after its pid died (kit item IN-20261030191146-aba1).
    # pid 999999 is never a Windows pid (they are multiples of 4); this test's own pid is a live one.
    $runsD = Join-Path $repo '.streams\suites\runs'; New-Item -ItemType Directory -Path $runsD -Force | Out-Null
    $rStart = (Get-Date).ToUniversalTime().AddMinutes(-30).ToString('yyyy-MM-ddTHH:mm:ssZ')
    @{ id = 'run-G1-90'; group = 'G1'; tier = '2'; status = 'running'; startedAt = $rStart; pid = 999999 } | ConvertTo-Json | Set-Content (Join-Path $runsD 'run-G1-90.json')
    @{ id = 'run-G1-91'; group = 'G1'; tier = '2'; status = 'running'; startedAt = $rStart; pid = $PID } | ConvertTo-Json | Set-Content (Join-Path $runsD 'run-G1-91.json')
    $wr = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    $r90 = Get-Content -Raw (Join-Path $runsD 'run-G1-90.json') | ConvertFrom-Json; $r91 = Get-Content -Raw (Join-Path $runsD 'run-G1-91.json') | ConvertFrom-Json
    Case 'watchdog marks a running suite run whose process is gone abandoned' (($wr -join ' ') -match 'ABANDONED run-G1-90 \(process 999999 is gone\)' -and $r90.status -eq 'abandoned') ($wr -join ' | ')
    Case 'watchdog leaves a running suite run whose process lives' ($r91.status -eq 'running' -and ($wr -join ' ') -notmatch 'run-G1-91') ($wr -join ' | ')
    Remove-Item -LiteralPath (Join-Path $runsD 'run-G1-90.json'), (Join-Path $runsD 'run-G1-91.json') -Force

    # Stream scratch ({ScratchRoot}\streams\<repo>): a folder nothing has written to for a day goes; a fresh one stays.
    $scr = Join-Path $env:STREAM_SCRATCH_ROOT (Split-Path -Leaf $repo)
    $oldProbe = Join-Path $scr 'G1.T9-probe'; $newProbe = Join-Path $scr 'G1.T9-skeptic'
    New-Item -ItemType Directory -Path $oldProbe, $newProbe -Force | Out-Null
    Set-Content (Join-Path $oldProbe 'x.txt') 'old'; Set-Content (Join-Path $newProbe 'x.txt') 'new'
    (Get-Item (Join-Path $oldProbe 'x.txt')).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddHours(-30)
    # the folder's own times count too (a fresh copy holds old files), so a truly stale folder is old all through
    $od = Get-Item $oldProbe; $od.CreationTimeUtc = (Get-Date).ToUniversalTime().AddHours(-30); $od.LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddHours(-30)
    $ws = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'watchdog sweeps a day-old stream scratch folder and keeps a fresh one' ((-not (Test-Path $oldProbe)) -and (Test-Path $newProbe) -and (($ws -join ' ') -match 'SWEPT 1 stale stream scratch')) ($ws -join ' | ')
    Remove-Item -LiteralPath $newProbe -Recurse -Force

    # orphan: `building` with no claim at all. A young orphan is a live hand-off and is left alone; an old one is freed.
    $doc = J $repo; $t = $doc.tasks | Where-Object { $_.id -eq 'G1.T3' }
    $t.state = 'building'; $t.claim = $null
    $t.history = @($t.history) + @(@{ at = (Get-Date).ToUniversalTime().AddMinutes(-5).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'integ-1'; to = 'building'; note = 'suites' })
    $doc | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $repo '.streams\tasks.json')
    $w3 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'watchdog leaves a young claimless building task' (@($w3) -contains 'QUIET' -and (T $repo 'G1.T3').state -eq 'building') "$w3"
    # Age runs from the move INTO building, not from the newest note stamped `building`: a plan revise written while
    # the task sits there must not reset the clock or take the blame.
    $doc = J $repo; $t = $doc.tasks | Where-Object { $_.id -eq 'G1.T3' }
    $t.history[-1].at = (Get-Date).ToUniversalTime().AddMinutes(-90).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $t.history = @($t.history) + @(@{ at = (Get-Date).ToUniversalTime().AddMinutes(-1).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'coord-1'; to = 'building'; note = 'plan revise: deps +G1.T2' })
    $doc | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $repo '.streams\tasks.json')
    $w4 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'watchdog frees an orphaned building task' (($w4 -join ' ') -match 'FREED G1.T3' -and (T $repo 'G1.T3').state -eq 'ticketed') ($w4 -join ' ')
    Case 'orphan age and blame come from the move into building' (($w4 -join ' ') -match 'building since .* \(9\d min\) with no claim, set by integ-1') ($w4 -join ' ')

    # inbox sweep: an item left `taken` by a session that stopped working returns to the queue. Nothing released one
    # before, so a dead hold was permanent and only a human taking it over by hand could clear it.
    $ib = Join-Path $repo '.streams\inbox\stream-kit.md'
    function LastLine($file, $id) { @(@(Get-Content $file) | Where-Object { $_ -like "- $id | *" })[-1] }
    function LastField($file, $id, [int] $n) { (((LastLine $file $id).Substring(2)) -split ' \| ')[$n] }
    function AgeHold($file, $id, $who, [int] $min) {
        $old = (Get-Date).ToUniversalTime().AddMinutes(-$min).ToString('yyyy-MM-ddTHH:mm:ssZ')
        # The pattern is built into a variable first. Inline, the comma binds tighter than the +, so
        # `-replace 'a' + $x + 'b', $new` hands -replace ONE array operand and no replacement, and the line is gutted.
        $pat = '\| \S+ \| ' + [regex]::Escape($who) + ' \| taken'
        $new = "| $old | $who | taken"
        Set-Content $file (@(Get-Content $file) | ForEach-Object {
            if ($_ -like "- $id | *" -and $_ -match "\| $who \| taken") { $_ -replace $pat, $new } else { $_ } })
    }
    $inId = ((& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'sweep probe | with a pipe' -Task G1.T3 -Evidence 'ev1') -split ' ')[1]
    # integ-1 has just driven this board, so it is working: its hold stands however old the `taken` line is.
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $inId -Status taken -By integ-1 | Out-Null
    AgeHold $ib $inId 'integ-1' 40
    $w5 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'watchdog keeps an old inbox hold whose holder still works the board' (($w5 -join ' ') -notmatch "RELEASED $inId" -and (LastField $ib $inId 3) -eq 'taken') ($w5 -join ' ')
    # ghost-1 has never touched tasks.json, so there is no evidence it is alive and its hold is past the limit.
    # Its take line is written straight in: Set-InboxItem refuses to hand an item from a holder still on the board.
    Add-Content $ib "- $inId | $(Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ssZ') | ghost-1 | taken | -"
    AgeHold $ib $inId 'ghost-1' 40
    $w6 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'watchdog releases an inbox hold whose holder went silent' (($w6 -join ' ') -match "RELEASED $inId in stream-kit" -and (LastField $ib $inId 3) -eq 'open') ($w6 -join ' ')
    # The released line still carries the filing, so the next taker reads the same kind, task, ask and evidence - and it
    # now also says, in the two fields a reader sees, that the WATCHDOG re-opened it and who went silent. Before
    # 2026-09-30 the line was a byte copy of the filing, so it read as the filer re-filing the item moments ago and two
    # authors wrote the same amendment.
    Case 'released inbox item keeps its filer, kind, task, ask and evidence' (
        (LastField $ib $inId 2) -like 'owner (WATCHDOG RE-OPEN*' -and (LastField $ib $inId 4) -eq 'request' -and (LastField $ib $inId 5) -eq 'G1.T3' -and
        (LastField $ib $inId 6) -like '*sweep probe / with a pipe' -and (LastField $ib $inId 7) -eq 'ev1') (LastLine $ib $inId)
    Case 'a re-opened item names the watchdog and the silent holder where a reader sees it' (
        (LastField $ib $inId 2) -like '*(WATCHDOG RE-OPEN, previous holder ghost-1 silent 4* min)' -and
        (LastField $ib $inId 6) -like 'RE-OPENED BY THE WATCHDOG - WATCHDOG RE-OPEN, previous holder ghost-1 silent 4* min, limit 30 min. CHECK*') (LastLine $ib $inId)
    Case 'the re-opened item is what Get-InboxItems shows, watchdog marker and all' (
        ((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' ') -like "*$inId*WATCHDOG RE-OPEN, previous holder ghost-1*") (
        ((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' '))
    Case 'inbox release is recorded in decisions.md' ((Get-Content -Raw (Join-Path $repo '.streams\decisions.md')) -match "RELEASED $inId")
    # A prose-only item writes nothing to tasks.json for its whole life, so the board cannot show its holder is alive.
    # An inbox event by the same session is evidence too: here prose-1 holds one aged item and has just taken another.
    $inId2 = ((& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'prose only, no board write' -Task G1.T3 -Evidence 'ev2') -split ' ')[1]
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $inId2 -Status taken -By prose-1 | Out-Null
    AgeHold $ib $inId2 'prose-1' 40
    $inId3 = ((& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'the second item this holder touched' -Task G1.T3 -Evidence 'ev3') -split ' ')[1]
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $inId3 -Status taken -By prose-1 | Out-Null
    $w7 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'a holder alive only through its inbox events keeps its hold' (($w7 -join ' ') -notmatch "RELEASED $inId2" -and (LastField $ib $inId2 3) -eq 'taken') ($w7 -join ' ')
    # A released item is open, so the next session may simply take it; no human takeover step is needed.
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $inId -Status taken -By kit-2 | Out-Null
    Case 'a released inbox item can be taken again' ((LastField $ib $inId 3) -eq 'taken' -and (LastField $ib $inId 2) -eq 'kit-2') (LastLine $ib $inId)
    # A holder deep in one item beats its ROW claim, never the item: past the inbox limit the item stays taken while
    # that session still writes to tasks.json, so a pre-stage cannot take it from a live holder (kit item IN-20261124223506-acbf).
    $lbId = ((& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'live claim holder probe' -Task G1.T3) -split ' ')[1]
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $lbId -Status taken -By live-b | Out-Null
    AgeHold $ib $lbId 'live-b' 40
    $lbTf = Join-Path $repo '.streams\tasks.json'; $lbBytes = [IO.File]::ReadAllBytes($lbTf)
    $lbDoc = Get-Content -Raw $lbTf | ConvertFrom-Json -AsHashtable -Depth 50
    $lbRow = @($lbDoc['tasks'] | Where-Object { $_['id'] -eq 'G1.T3' })[0]
    $lbRow['history'] = @($lbRow['history']) + @(@{ at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'live-b'; to = 'building'; note = 'claim beat probe' })
    [IO.File]::WriteAllText($lbTf, ($lbDoc | ConvertTo-Json -Depth 50))
    $lbTake = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $lbId -Status taken -By pre-stage-x
    $lbOpen = (& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' '
    Case 'a taken item past its limit stays held while its holder writes to the board' (($lbTake -join ' ') -like 'ALREADY*' -and $lbOpen -notlike "*$lbId*" -and (LastField $ib $lbId 2) -eq 'live-b') "$($lbTake -join ' ') / $(LastLine $ib $lbId)"
    [IO.File]::WriteAllBytes($lbTf, $lbBytes)
    $lbTake2 = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $lbId -Status taken -By pre-stage-x
    Case 'the same aged item opens once its holder is silent on the board too' ((LastField $ib $lbId 2) -eq 'pre-stage-x') "$($lbTake2 -join ' ') / $(LastLine $ib $lbId)"
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $lbId -Status done -By pre-stage-x -Note 'probe' | Out-Null
    # A held item leaves -Open until its condition is met: a time, or named tasks reaching a state, whichever first.
    $hId = ((& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'held probe' -Task G1.T3) -split ' ')[1]
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status taken -By kit-h | Out-Null
    $hNo = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status held -By kit-h
    Case 'held with no condition is refused' (($hNo -join ' ') -like 'REFUSED*' -and $LASTEXITCODE -eq 2) ($hNo -join ' ')
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status held -By kit-h -Until ((Get-Date).ToUniversalTime().AddHours(2).ToString('o')) -Note 'wait' | Out-Null
    Case 'a held item stays out of -Open while its time is ahead' (
        (LastField $ib $hId 3) -eq 'held' -and (LastField $ib $hId 4) -like 'until: *; wait' -and
        ((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' ') -notlike "*$hId*") (LastLine $ib $hId)
    $hTake = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status taken -By kit-x
    Case 'an unmet held item cannot be taken' (($hTake -join ' ') -like 'ALREADY*') ($hTake -join ' ')
    $hRe = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status held -By kit-h -Until ((Get-Date).ToUniversalTime().AddHours(3).ToString('o')) -Note 'rewait'
    Case 'the holder can re-hold a held item with new conditions' (
        ($hRe -join ' ') -like "ok $hId held*" -and (LastField $ib $hId 3) -eq 'held' -and (LastField $ib $hId 4) -like 'until: *; rewait') "$($hRe -join ' ') / $(LastLine $ib $hId)"
    $hReX = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status held -By kit-x -Until ((Get-Date).ToUniversalTime().AddHours(4).ToString('o'))
    Case 'another session cannot re-hold a held item' (($hReX -join ' ') -like 'NOT-HELD*' -and $LASTEXITCODE -eq 8 -and (LastField $ib $hId 2) -eq 'kit-h') ($hReX -join ' ')
    $past = (Get-Date).ToUniversalTime().AddMinutes(-5).ToString('yyyy-MM-ddTHH:mm:ssZ')
    Add-Content $ib "- $hId | $(Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ssZ') | kit-h | held | until: $past"
    Case 'a held item opens once its time has passed' (((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' ') -like "*$hId | held*") (LastLine $ib $hId)
    # A note the holder writes after its held line must not erase the hold condition (kit item IN-20261127171111-bc6b).
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status note -By kit-h -Note 'still waiting on the base' | Out-Null
    Case 'a met held item stays open after a later holder note' ((LastField $ib $hId 3) -eq 'note' -and ((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' ') -like "*$hId | held*") (LastLine $ib $hId)
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status taken -By kit-h | Out-Null
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status held -By kit-h -After G1.T3 -State integrated | Out-Null
    $tf = Join-Path $repo '.streams\tasks.json'; $tBytes = [IO.File]::ReadAllBytes($tf)
    $tDoc = Get-Content -Raw $tf | ConvertFrom-Json -AsHashtable -Depth 50
    $t3 = @($tDoc['tasks'] | Where-Object { $_['id'] -eq 'G1.T3' })[0]
    $t3['state'] = 'built'; [IO.File]::WriteAllText($tf, ($tDoc | ConvertTo-Json -Depth 50))
    Case 'a held item stays closed while a named task is short of the state' (
        (LastField $ib $hId 4) -eq 'after: G1.T3 integrated' -and ((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' ') -notlike "*$hId*") (LastLine $ib $hId)
    $t3['state'] = 'integrated'; [IO.File]::WriteAllText($tf, ($tDoc | ConvertTo-Json -Depth 50))
    Case 'a held item opens when every named task reaches the state' (((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' ') -like "*$hId | held*")
    $hT2 = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status taken -By kit-y
    Case 'a met held item can be taken' (($hT2 -join ' ') -like "ok $hId taken") ($hT2 -join ' ')
    [IO.File]::WriteAllBytes($tf, $tBytes)
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $hId -Status done -By kit-y | Out-Null
    # The status tick's wake step (Get-InboxItems.ps1 -Wake) writes one woken line per met held item, never for an unmet one.
    $wId = ((& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'wake probe') -split ' ')[1]
    $wId2 = ((& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'wake probe unmet') -split ' ')[1]
    foreach ($x in @($wId, $wId2)) { & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $x -Status taken -By kit-w | Out-Null }
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $wId2 -Status held -By kit-w -Until ((Get-Date).ToUniversalTime().AddHours(2).ToString('o')) | Out-Null
    Add-Content $ib "- $wId | $(Get-Date -AsUTC -Format 'yyyy-MM-ddTHH:mm:ssZ') | kit-w | held | until: $((Get-Date).ToUniversalTime().AddMinutes(-5).ToString('yyyy-MM-ddTHH:mm:ssZ'))"
    $wk1 = @(& "$S\Get-InboxItems.ps1" -Repo $repo -All -Wake -By st-1)
    Case 'the wake step writes a woken line for a met held item only' (
        ($wk1 -contains "WOKEN stream-kit $wId") -and ($wk1 -notcontains "WOKEN stream-kit $wId2") -and
        (LastField $ib $wId 3) -eq 'woken' -and (LastField $ib $wId 2) -eq 'st-1' -and (LastField $ib $wId 4) -like 'met: until: *' -and
        (LastField $ib $wId2 3) -eq 'held') ($wk1 -join ' / ')
    $wk2 = @(& "$S\Get-InboxItems.ps1" -Repo $repo -All -Wake -By st-1)
    Case 'a woken item is open and a second wake writes nothing' (
        ($wk2 -join ' ') -eq 'WAKE-DONE 0' -and ((& "$S\Get-InboxItems.ps1" -Repo $repo -Skill stream-kit -Open) -join ' ') -like "*$wId | woken*") ($wk2 -join ' / ')
    $wPg = Join-Path $repo 'held-page.html'; [void](& "$S\Build-StatusPage.ps1" -Repo $repo -Session kit-w -Out $wPg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $wHtml = Get-Content -LiteralPath $wPg -Raw
    Case 'the status page lists a held item with what it waits on' ($wHtml -match "<h3>Held</h3>[\s\S]*$([regex]::Escape($wId2))[\s\S]*until: [\s\S]*wake probe unmet" -and $wHtml -notmatch "<h3>Held</h3>[\s\S]*$([regex]::Escape($wId))<") ([regex]::Match($wHtml, '<h3>Held</h3>[\s\S]{0,400}').Value)
    $wD2 = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $wId2 -Status done -By kit-w
    $wD3 = & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $wId -Status done -By kit-x
    Case 'the holder may close its held item; nobody may close a woken item untaken' (($wD2 -join ' ') -eq "ok $wId2 done" -and ($wD3 -join ' ') -like 'NOT-HELD*') "$wD2 / $wD3"
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $wId -Status taken -By kit-w | Out-Null
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $wId -Status done -By kit-w | Out-Null
    # -Key refuses a second filing of one request while the first item is live, and accepts it again once it is done.
    $kS1 = @(& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'key probe' -Key 'G1.T3:dup probe')
    $kId = ($kS1[-1] -split ' ')[1]
    $kLen = (Get-Content $ib).Count
    $kS2 = @(& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'key probe again' -Key 'G1.T3:dup  probe'); $kX2 = $LASTEXITCODE
    Case 'a send whose key matches an open item writes nothing and names it' (
        ($kS1[-1] -like 'SENT *') -and (LastField $ib $kId 6) -like '*key probe key=G1.T3:dup-probe' -and
        ($kS2 -join ' ') -like "DUPLICATE $kId stream-kit*" -and $kX2 -eq 10 -and (Get-Content $ib).Count -eq $kLen) "$($kS1 -join ' ') / $($kS2 -join ' ') exit $kX2"
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $kId -Status taken -By kit-k | Out-Null
    $kS3 = @(& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'key probe taken' -Key 'G1.T3:dup-probe'); $kX3 = $LASTEXITCODE
    $kS4 = @(& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-plan -From owner -Kind request -Ask 'key probe other inbox' -Key 'G1.T3:dup-probe'); $kX4 = $LASTEXITCODE
    $kS5 = @(& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'no key one'); $kS6 = @(& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'no key one')
    Case 'a key matches a taken item; another inbox and keyless sends are not checked' (
        ($kS3 -join ' ') -like "DUPLICATE $kId*" -and $kX3 -eq 10 -and ($kS4 -join ' ') -like 'SENT *' -and $kX4 -eq 0 -and
        ($kS5 -join ' ') -like 'SENT *' -and ($kS6 -join ' ') -like 'SENT *') "$($kS3 -join ' ') / $($kS4 -join ' ') / $($kS5 -join ' ') / $($kS6 -join ' ')"
    & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $kId -Status done -By kit-k | Out-Null
    $kS7 = @(& "$S\Send-InboxItem.ps1" -Repo $repo -To stream-kit -From owner -Kind request -Ask 'key probe after done' -Key 'G1.T3:dup-probe'); $kX7 = $LASTEXITCODE
    Case 'the same key is accepted again once the first item is done' (($kS7 -join ' ') -like 'SENT *' -and $kX7 -eq 0) "$($kS7 -join ' ') exit $kX7"
    foreach ($x in @($kS5, $kS6, $kS7)) { $xi = ($x[-1] -split ' ')[1]; & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $xi -Status taken -By kit-k | Out-Null; & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-kit -Id $xi -Status done -By kit-k | Out-Null }
    $kP = ($kS4[-1] -split ' ')[1]; & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-plan -Id $kP -Status taken -By plan-k | Out-Null; & "$S\Set-InboxItem.ps1" -Repo $repo -Skill stream-plan -Id $kP -Status done -By plan-k | Out-Null
    # Send-OwnerAnswer.ps1 files one answer per target in the owner-answers inbox; a bad target or a gate answer that
    # is not pass or fail writes nothing.
    $oaF = Join-Path $repo '.streams\inbox\owner-answers.md'
    $oa1 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'gate:G1.T3' -Answer 'pass looks right'); $oaX1 = $LASTEXITCODE
    $oaId = ($oa1[-1] -split ' ')[1]
    $oaLen = (Get-Content $oaF).Count
    $oa2 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'gate:G1.T3' -Answer 'fail after all'); $oaX2 = $LASTEXITCODE
    $oa3 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'gate:G1.T4' -Answer 'maybe'); $oaX3 = $LASTEXITCODE
    $oa4 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'bogus:x' -Answer 'pass'); $oaX4 = $LASTEXITCODE
    $oa5 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'questions:Q7' -Answer 'use the default'); $oaX5 = $LASTEXITCODE
    $oaOpen = @(& "$S\Get-InboxItems.ps1" -Repo $repo -Skill owner-answers -Open)
    Case 'Send-OwnerAnswer files one answer per target in owner-answers; bad targets and non pass/fail gates are refused' (
        ($oa1[-1] -like 'SENT *') -and $oaX1 -eq 0 -and (LastField $oaF $oaId 5) -eq 'G1.T3' -and
        (LastField $oaF $oaId 6) -like 'gate:G1.T3 => pass looks right key=gate:G1.T3' -and
        ($oa2 -join ' ') -like "DUPLICATE $oaId*" -and $oaX2 -eq 10 -and
        ($oa3 -join ' ') -like 'REFUSED*' -and $oaX3 -eq 2 -and ($oa4 -join ' ') -like 'REFUSED*' -and $oaX4 -eq 2 -and
        ($oa5[-1] -like 'SENT *') -and $oaX5 -eq 0 -and $oaOpen.Count -eq 2 -and
        ((Get-Content $oaF).Count -eq $oaLen + 1)) "$($oa1 -join ' ') / $($oa2 -join ' ') / $($oa3 -join ' ') / $($oa4 -join ' ') / $($oa5 -join ' ') / open $($oaOpen.Count)"
    foreach ($x in @($oa1, $oa5)) { $xi = ($x[-1] -split ' ')[1]; & "$S\Set-InboxItem.ps1" -Repo $repo -Skill owner-answers -Id $xi -Status taken -By coord-k | Out-Null; & "$S\Set-InboxItem.ps1" -Repo $repo -Skill owner-answers -Id $xi -Status done -By coord-k | Out-Null }
    # Apply-OwnerAnswer.ps1 applies each answer through the verb that owns it: a gate answer becomes the integrator's
    # gate command, a question override becomes a plan item, and every applied answer is closed with what was done.
    $ap1 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'gate:G1.T9' -Answer 'fail colors are off'); $ap1i = ($ap1[-1] -split ' ')[1]
    $ap2 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'gate:G1.T8' -Answer 'pass'); $ap2i = ($ap2[-1] -split ' ')[1]
    $ap3 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'questions:Q8' -Answer 'keep the default'); $ap3i = ($ap3[-1] -split ' ')[1]
    $apOut = @(& "$S\Apply-OwnerAnswer.ps1" -Repo $repo -Session coord-k); $apX = $LASTEXITCODE
    $apInt = Get-Content (Join-Path $repo '.streams\inbox\stream-integrate.md') -Raw
    $apPlan = Get-Content (Join-Path $repo '.streams\inbox\stream-plan.md') -Raw
    $apLeft = @(& "$S\Get-InboxItems.ps1" -Repo $repo -Skill owner-answers -Open | Where-Object { $_ -like 'IN-*' })
    $apOa = Get-Content $oaF -Raw
    Case 'Apply-OwnerAnswer forwards gate answers to the integrator and question overrides to the planner, then closes them' (
        $apX -eq 0 -and ($apOut[-1] -eq 'APPLY-DONE 3') -and
        $apInt -match '\| G1\.T9 \| gate G1\.T9 fail "colors are off"' -and $apInt -match '\| G1\.T8 \| gate G1\.T8 pass "owner answer ' -and
        $apPlan -match "Owner answer $ap3i to questions\.md 'Q8': keep the default" -and $apLeft.Count -eq 0 -and
        $apOa -match "$ap1i \| [^|]+ \| coord-k \| done \| forwarded gate G1\.T9 fail to stream-integrate as IN-" -and
        $apOa -match "$ap3i \| [^|]+ \| coord-k \| done \| forwarded question 'Q8' to stream-plan as IN-") "$($apOut -join ' / ') exit $apX open $($apLeft.Count)"
    $ap4 = @(& "$S\Send-OwnerAnswer.ps1" -Repo $repo -Target 'worktree:G1.T77' -Answer 'not yet'); $ap4i = ($ap4[-1] -split ' ')[1]
    $apSt = $null; try { $apSt = & "$S\Get-StreamStatus.ps1" -Repo $repo -Json | ConvertFrom-Json } catch { $apSt = $null }
    Case 'the status model lists an owner answer not yet applied under owner.answers' ($null -ne $apSt -and (@($apSt.owner.answers) -join ' ') -like "*$ap4i*worktree:G1.T77 => not yet*" -and (@($apSt.owner.answers) -join ' ') -notlike '*key=*') "$(@($apSt.owner.answers) -join ' / ')"
    $apOut2 = @(& "$S\Apply-OwnerAnswer.ps1" -Repo $repo -Session coord-k)
    Case 'Apply-OwnerAnswer keeps a worktree when the answer does not confirm removal' (($apOut2 -join ' ') -like "*DECLINED $ap4i *tree kept*") "$($apOut2 -join ' / ')"
    # These files are hand-editable and the watchdog reads all six every tick, so a truncated line is skipped rather
    # than thrown on: one bad line must not take the claim breaking and the worktree reaper down with it.
    Add-Content $ib "- IN-truncated-0000 | -"
    $w7 = & "$S\Invoke-Watchdog.ps1" -Repo $repo -Session status-1
    Case 'a truncated inbox line is skipped, not thrown on' ($null -ne $w7) "$w7"

    # stale tasks.json lock is broken, not waited on forever
    Set-Content (Join-Path $repo '.streams\tasks.json.lock') '{"session":"dead"}'
    (Get-Item (Join-Path $repo '.streams\tasks.json.lock')).LastWriteTime = (Get-Date).AddMinutes(-5)
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T3 -Role integrate -Session integ-1 -Note 'after stale lock' | Out-Null
    Case 'stale lock broken and logged' ($LASTEXITCODE -eq 0 -and (Get-Content -Raw (Join-Path $repo '.streams\decisions.md')) -match 'broke stale tasks.json lock')

    # integration fix task joins an open task on the same file
    $fix = @{ tasks = @(@{ id = 'G1.F1'; group = 'G1'; title = 'fix c'; why = @('AC-3'); kind = 'code'; writeSet = @('c.txt'); estMinutes = 10 }) }
    $ff = Join-Path $Scratch 'fix.json'; $fix | ConvertTo-Json -Depth 10 | Set-Content $ff
    $o = & "$S\Add-Tasks.ps1" -Repo $repo -Role integrate -Session integ-1 -File $ff
    Case 'fix on open task file joins it' (($o -join ' ') -match 'JOINED G1.F1 into G1.T3' -and -not ((J $repo).tasks | Where-Object { $_.id -eq 'G1.F1' }))
    $fix2 = @{ tasks = @(@{ id = 'G1.F2'; group = 'G1'; title = 'fix d'; why = @('AC-1'); kind = 'code'; writeSet = @('d.txt'); estMinutes = 10 }) }
    $ff2 = Join-Path $Scratch 'fix2.json'; $fix2 | ConvertTo-Json -Depth 10 | Set-Content $ff2
    & "$S\Add-Tasks.ps1" -Repo $repo -Role integrate -Session integ-1 -File $ff2 | Out-Null
    Case 'new fix task enters planned with origin integration' ((T $repo 'G1.F2').state -eq 'planned' -and (T $repo 'G1.F2').origin -eq 'integration')

    # illegal transition refused
    & "$S\Update-Task.ps1" -Repo $repo -Task G1.T3 -Role integrate -Session integ-1 -To integrated 2>&1 | Out-Null
    Case 'illegal transition refused' ($LASTEXITCODE -ne 0 -and (T $repo 'G1.T3').state -eq 'ticketed')

    $st = & "$S\Get-StreamStatus.ps1" -Repo $repo
    Case 'status prints 6 lines' (@($st).Count -eq 6) ($st -join ' / ')
    $sj = & "$S\Get-StreamStatus.ps1" -Repo $repo -Json | ConvertFrom-Json
    Case 'status json lists all tasks' (@($sj.tasks).Count -eq 5)

    # The status page carries the PENDING owner-question count as a top tile. It was only in the Owner queue panel four
    # sections down, so a queue of 442 was invisible at a glance (2026-09-29). RESOLVED lines must not be counted: an
    # answered question is rewritten in place with a leading RESOLVED token and Get-StreamStatus already skips it.
    # The tile's big number is the ESCALATION count ('- ' bullets), NOT the whole queue: the '<task> | <question> |
    # <default applied> | <reasoning>' lines are decisions already taken under standing owner authority, and on
    # 2026-09-29 they were 604 of 620, so one number over both was useless for triage. The fixture holds both shapes
    # plus a resolved one of each, so these clauses fail if the tile ever counts the queue again.
    $qf = Join-Path $repo '.streams\owner\questions.md'
    Set-Content $qf @(
        '- G1.T1 escalation one | the owner has to choose',
        '- G1.T2 escalation two | the owner has to choose',
        'RESOLVED - G1.T3 escalation answered | the owner chose',
        'G1.T1 | applied default one | rec | why',
        'G1.T1 | applied default two | rec | why',
        'RESOLVED G1.T1 | answered already | rec | why',
        'G1.T2 | applied default three | rec | why')
    $sq = & "$S\Get-StreamStatus.ps1" -Repo $repo -Json | ConvertFrom-Json
    Case 'status json counts the whole owner queue' (@($sq.owner.questions).Count -eq 5) ('queue count is ' + @($sq.owner.questions).Count)
    Case 'status json counts the escalations apart' (@($sq.owner.escalations).Count -eq 2) ('escalation count is ' + @($sq.owner.escalations).Count)
    $pg = Join-Path $Scratch 'status-tile.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-tile -Out $pg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $html = Get-Content -Raw $pg
    Case 'LOCAL-TIME: status page header shows local time and the next update, no UTC stamp' (($html -notmatch '\d\dZ UTC</div>') -and ($html -match 'id="next-update" data-next="\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ">next update \d\d:\d\d \S+</span>') -and ($html -match 'update overdue')) 'header still shows UTC or lacks next update / overdue check'
    Case 'the status page carries an owner-questions tile' ($html -match '<span>owner questions') 'no owner-questions tile'
    Case 'the tile counts only the escalation bullets' ($html -match '(?s)<a class="tile owner"[^>]*><b>2</b>') 'tile count is not 2'
    Case 'the tile does NOT count the whole queue' ($html -notmatch '(?s)<a class="tile owner"[^>]*><b>5</b>') 'tile shows the whole-queue count'
    Case 'the tile names the applied defaults as the second number' ($html -match '(?s)<a class="tile owner".*?3 applied') 'tile does not name the applied defaults'
    Case 'the tile links to the question list' ($html -match 'href="#owner-questions"' -and $html -match '<div class="panel" id="owner-questions">') 'tile link or panel anchor missing'
    Case 'the question list itself keeps both shapes and drops the resolved lines' (($html -match 'applied default three') -and ($html -match 'escalation two') -and ($html -notmatch 'answered already') -and ($html -notmatch 'escalation answered')) 'resolved line leaked into the page or a shape was dropped'
    # A resolved line may keep its bullet ahead of the token ('- RESOLVED - ...'); the planner wrote 128 such lines
    # on 2026-11-24 and the tile counted them as open (kit item IN-20261124184245-7cd6).
    $qfPrevBr = Get-Content $qf
    Set-Content $qf @(
        '- G1.T1 escalation one | the owner has to choose',
        '- RESOLVED - G1.T3 escalation answered | the owner chose',
        '- RESOLVED G1.T1 | answered already | rec | why',
        'G1.T2 | applied default three | rec | why')
    $sqBr = & "$S\Get-StreamStatus.ps1" -Repo $repo -Json | ConvertFrom-Json
    Case 'BULLET-RESOLVED: a bulleted RESOLVED line is out of the queue and the escalations' ((@($sqBr.owner.questions).Count -eq 2) -and (@($sqBr.owner.escalations).Count -eq 1)) ('questions ' + @($sqBr.owner.questions).Count + ' escalations ' + @($sqBr.owner.escalations).Count)
    Set-Content $qf $qfPrevBr
    # OWNER PROMPTS (kit item IN-20261025224357-fa2a): a runner's 'permission prompt in tab' ESCALATE line is its own
    # number and panel, never an owner question; a real ESCALATE question still counts as one. RESOLVED stays out of both.
    $qfOwnerPrompt = @(
        '- ESCALATE build-prompt-1 | permission prompt in tab Builder 7 : Bash: destructive-path-guard: stubcmd | the session waits on the owner; its unit timeout is paused | answer the prompt in that tab [prompt-x]',
        'RESOLVED - ESCALATE build-prompt-2 | permission prompt in tab Builder 8 : Bash: stubold | the session waits on the owner | answer the prompt in that tab [prompt-y] (answered x)',
        '- ESCALATE G1.T9 | real owner question with no default')
    # Since kit item IN-20261025224420-209f the runner writes prompts to owner\permission-prompts.md; a legacy prompt
    # line left in questions.md is history and counts as neither a question nor a prompt.
    $pfOp = Join-Path $repo '.streams\owner\permission-prompts.md'
    $qfPrevOp = Get-Content $qf
    Set-Content $pfOp $qfOwnerPrompt[0..1]
    Set-Content $qf @($qfOwnerPrompt[2], '- ESCALATE build-prompt-old | permission prompt in tab Builder 6 : Bash: legacy | the session waits on the owner | answer the prompt in that tab [prompt-z]')
    $sqOp = & "$S\Get-StreamStatus.ps1" -Repo $repo -Json | ConvertFrom-Json
    Case 'OWNER-PROMPTS: status json splits prompts from questions' ((@($sqOp.owner.prompts).Count -eq 1) -and (@($sqOp.owner.escalations).Count -eq 1) -and (@($sqOp.owner.questions).Count -eq 1)) ('prompts ' + @($sqOp.owner.prompts).Count + ' escalations ' + @($sqOp.owner.escalations).Count + ' questions ' + @($sqOp.owner.questions).Count)
    $pgOp = Join-Path $Scratch 'status-prompts.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-tile -Out $pgOp -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $htmlOp = Get-Content -Raw $pgOp
    Case 'OWNER-PROMPTS: page renders 1 owner question and 1 owner prompt tile' (($htmlOp -match '<b>1</b><span>owner questions &middot; 0 applied') -and ($htmlOp -match 'href="#owner-prompts"><b>1</b><span>owner prompts</span>')) 'tiles not 1 and 1'
    Case 'OWNER-PROMPTS: prompt panel lists tab, session and blocked command; resolved prompt absent' (($htmlOp -match 'id="owner-prompts"') -and ($htmlOp -match 'Builder 7</td><td class="id">build-prompt-1</td><td class="note">Bash: destructive-path-guard: stubcmd</td>') -and ($htmlOp -notmatch 'build-prompt-2')) 'prompt panel row wrong or resolved leaked'
    # ACTIVATION-GATE (kit item IN-20261211001344-8c5f): a gate notice Activate-Group writes is not an escalation.
    $qfPrevAg = Get-Content $qf
    Set-Content $qf @('- 2026-12-08 10:12 EST ACTIVATION-GATE G9.T36 (G9 is the focus group): Owner gate: one run. Run /stream-integrate gate G9.T36 pass|fail when its evidence is ready.', '- ESCALATE G1.T9 | real owner question with no default')
    $sqAg = & "$S\Get-StreamStatus.ps1" -Repo $repo -Json | ConvertFrom-Json
    Case 'ACTIVATION-GATE: a gate notice is not an escalation; a real one still is' ((@($sqAg.owner.escalations).Count -eq 1) -and ((@($sqAg.owner.escalations) -join ' ') -match 'G1\.T9')) ('escalations ' + (@($sqAg.owner.escalations) -join ' || '))
    Set-Content $qf $qfPrevAg
    # SINCE-SEEN (kit item IN-20261123164859-56f4): the page lists what moved after the owner's last-seen marker.
    $ssPg = Join-Path $Scratch 'status-seen.html'
    $ssFile = Join-Path $repo '.streams\owner\last-seen.json'
    if (Test-Path $ssFile) { Remove-Item $ssFile }
    [void](& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-seen -Out $ssPg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    Case 'SINCE-SEEN: page without a marker says how to set one' ((Get-Content -Raw $ssPg) -match '(?s)id="since-seen".*?No marker yet.*?Set-OwnerSeen\.ps1') 'no since-seen panel or hint'
    $ssOut = @(& "$S\Set-OwnerSeen.ps1" -Repo $repo -At '2000-01-01T00:00:00Z')
    Case 'SINCE-SEEN: Set-OwnerSeen writes the marker' (($ssOut[-1] -like 'SEEN *') -and ((Get-Content -Raw $ssFile) -match '"at":"2000-01-01T00:00:00Z"')) ('out ' + ($ssOut -join ' / '))
    [void](& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-seen -Out $ssPg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $ssHtml = Get-Content -Raw $ssPg
    $ssRows = @((Get-Content (Join-Path $repo '.streams\tasks.json') -Raw | ConvertFrom-Json).tasks | Where-Object { @($_.history).Count -gt 0 }).Count
    Case 'SINCE-SEEN: an old marker lists every row with history, by state' (($ssRows -gt 0) -and ($ssHtml -match ('since [^:]+\d\d:\d\d \S+: ' + $ssRows + ' row\(s\) changed')) -and ($ssHtml -match 'class="flag seen-row">\S+ \d+: ')) ('rows ' + $ssRows)
    $ssRaw = [IO.File]::ReadAllText((Join-Path $repo '.streams\tasks.json'))
    $ssStamps = @([regex]::Matches($ssRaw, '"at"\s*:\s*"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $ssCut = ([datetime]::Parse($ssStamps[-1], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)).AddSeconds(-1).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $ssWant = @((ConvertFrom-Json $ssRaw -DateKind String).tasks | Where-Object { @(@($_.history) | Where-Object { [string]$_.at -gt $ssCut }).Count -gt 0 }).Count
    [void](& "$S\Set-OwnerSeen.ps1" -Repo $repo -At $ssCut)
    [void](& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-seen -Out $ssPg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    Case 'SINCE-SEEN: a marker one second before the newest entry lists only the rows moved after it (UTC, no offset)' (($ssWant -ge 1) -and ((Get-Content -Raw $ssPg) -match ('[^\d]' + $ssWant + ' row\(s\) changed'))) ('want ' + $ssWant + ' cut ' + $ssCut)
    [void](& "$S\Set-OwnerSeen.ps1" -Repo $repo -At ((Get-Date).ToUniversalTime().AddHours(1).ToString('yyyy-MM-ddTHH:mm:ssZ')))
    [void](& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-seen -Out $ssPg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    Case 'SINCE-SEEN: a fresh marker reads nothing changed' ((Get-Content -Raw $ssPg) -match '0 row\(s\) changed, 0 inbox item\(s\) filed</div>\s*<div class="empty">Nothing changed\.') 'fresh marker still lists changes'
    $ssBad = @(pwsh -NoProfile -File "$S\Set-OwnerSeen.ps1" -Repo $repo -At 'not-a-date'); $ssBadCode = $LASTEXITCODE
    Case 'SINCE-SEEN: a bad -At is refused, exit 2' (($ssBadCode -eq 2) -and ($ssBad[-1] -like 'REFUSED*')) ('exit ' + $ssBadCode + ' ' + ($ssBad -join ' / '))
    Remove-Item $ssFile
    Case 'OWNER-PROMPTS: a legacy prompt line in questions.md is neither a prompt nor a question' (($htmlOp -notmatch 'build-prompt-old') -and (-not (@($sqOp.owner.prompts) -match 'build-prompt-old'))) 'legacy prompt line counted'
    Set-Content $qf $qfPrevOp
    Remove-Item $pfOp -ErrorAction SilentlyContinue
    # The real board (no -MirrorFile) also mirrors to the machine profile's StatusPageDir (spec D17); a blank row
    # leaves the page in .streams\ alone. A throwaway profile stands in for ProfileMachineConfig.md.
    $iis = Join-Path $Scratch 'iis-speedy'
    $prof = Join-Path $Scratch 'profile-statuspage.md'
    Set-Content -LiteralPath $prof -Encoding utf8NoBOM -Value @('| Key | Value | Used by | Status |', '|---|---|---|---|', "| StatusPageDir | $iis | test | |")
    $gitPolicyProfile = $env:AI_MACHINE_CONFIG
    $env:AI_MACHINE_CONFIG = $prof
    $spOut = @(& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-dir)
    Case 'the board mirrors to {StatusPageDir}\status.html' ((Test-Path (Join-Path $iis 'status.html')) -and (($spOut -join ' ') -match 'mirrored to')) ($spOut -join ' | ')
    Set-Content -LiteralPath $prof -Encoding utf8NoBOM -Value @('| Key | Value | Used by | Status |', '|---|---|---|---|', '| StatusPageDir |  | test | |')
    $spOut2 = @(& "$S\Build-StatusPage.ps1" -Repo $repo -Session status-dir2)
    Case 'a blank StatusPageDir mirrors nowhere' (($spOut2 -join ' ') -notmatch 'mirrored to|MIRROR FAILED') ($spOut2 -join ' | ')
    $env:AI_MACHINE_CONFIG = $gitPolicyProfile   # back to the fixture Git policy profile

    # ---- predicted finish per group ----
    # The owner's question of this board is WHEN each priority group lands, and the answer must come from measured
    # delivery, not from an assumed number of builders. A second throwaway board is used because the histories have
    # to be exact: F1 delivers steadily, F2 has never delivered anything, F3 delivers fast but sits behind a long
    # serial chain. Those are the three cases the forecast has to get right, and each one failed a different way
    # while it was being written: a board rate split six ways dated every group the same, a group with no history
    # got a date out of a zero rate, and the downstream chain (Get-ChainMinutes) dated groups by OTHER groups' work.
    $fr = Join-Path $Scratch 'fcrepo'
    New-Item -ItemType Directory -Path $fr -Force | Out-Null
    git -C $fr init -q -b main; git -C $fr config user.email t@t; git -C $fr config user.name t; Grant-GitPolicy $fr
    Set-Content (Join-Path $fr 'x.txt') 'x'; git -C $fr add -A; git -C $fr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $fr | Out-Null
    $utc = (Get-Date).ToUniversalTime()
    function Landed([string] $id, [string] $g, [int] $est, [double] $hoursAgo) {
        @{ id = $id; group = $g; title = $id; why = @('AC-1'); kind = 'code'; writeSet = @("$id.txt"); dependsOn = @()
            estMinutes = $est; state = 'integrated'; claim = $null
            history = @(@{ at = $utc.AddHours(-$hoursAgo).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'integ-1'; to = 'integrated'; note = 'applied' }) }
    }
    function Togo([string] $id, [string] $g, [int] $est, [string[]] $deps) {
        @{ id = $id; group = $g; title = $id; why = @('AC-1'); kind = 'code'; writeSet = @("$id.txt"); dependsOn = @($deps)
            estMinutes = $est; state = 'planned'; claim = $null
            history = @(@{ at = $utc.AddHours(-30).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'plan-1'; to = 'planned'; note = 'added' }) }
    }
    function Gated([string] $id, [string] $g, [string] $kind, [int] $est, [string[]] $deps) {
        $t = Togo $id $g $est $deps; $t.kind = $kind; $t.writeSet = @(); $t
    }
    $fdoc = @{
        groups = @(
            @{ id = 'F1'; name = 'steady'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-X') } }
            @{ id = 'F2'; name = 'silent'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-Y') } }
            @{ id = 'F3'; name = 'chained'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-Z') } }
            @{ id = 'F4'; name = 'repriced'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-R') } }
            @{ id = 'F5'; name = 'repriced and chained'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-S') } }
            @{ id = 'F6'; name = 'one big row'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-T') } })
        tasks = @(
            # F1: 400 est-min landed inside 24 h over 4 tasks, so the 24 h window is used as is: 16.67 min/h
            # against 100 min of work left = 360 min, and the 100 min floor does not bind.
            (Landed 'F1.T1' 'F1' 100 2), (Landed 'F1.T2' 'F1' 100 4), (Landed 'F1.T3' 'F1' 100 6), (Landed 'F1.T4' 'F1' 100 8),
            (Togo 'F1.T5' 'F1' 100 @()),
            # ...and an owner gate and the integration row behind it. Neither is builder or author work (the gate waits
            # on the owner, the integration row on the Tier 2 run), so neither reaches F1's work left, its chain floor
            # or the focus pool: every F1 number below is the same as without them (kit item IN-20261019192925-bbd8).
            (Gated 'F1.G1' 'F1' 'gate' 500 @('F1.T5')), (Gated 'F1.T900' 'F1' 'integration' 900 @('F1.G1')),
            # F2: nothing has ever landed, so there is no rate and the honest answer is no date at all.
            (Togo 'F2.T1' 'F2' 50 @()), (Togo 'F2.T2' 'F2' 50 @()),
            # F3: 3000 est-min landed in 24 h = 125 min/h, which would take 864 min for the 1800 left, but the three
            # tasks are strictly serial, so 1800 min of chain is the earliest it can finish and the floor wins.
            (Landed 'F3.T1' 'F3' 600 3), (Landed 'F3.T2' 'F3' 600 5), (Landed 'F3.T3' 'F3' 600 7),
            (Landed 'F3.T4' 'F3' 600 9), (Landed 'F3.T5' 'F3' 600 11),
            (Togo 'F3.T6' 'F3' 600 @()), (Togo 'F3.T7' 'F3' 600 @('F3.T6')), (Togo 'F3.T8' 'F3' 600 @('F3.T7')),
            # F4: the REPRICED board. Five landed rows at 600 and three parallel to-go rows at 80, which is the 7.5x
            # split this board really had on 2026-09-30. Summing the landed estimates gives 125 min/h against 240 min
            # left = 115 min, a date inside two hours for three untouched tasks. Counting completions gives
            # 5/24 = 0.208 task/h, so three rows take 14.4 h = 864 min however the estimates are priced.
            (Landed 'F4.T1' 'F4' 600 3), (Landed 'F4.T2' 'F4' 600 5), (Landed 'F4.T3' 'F4' 600 7),
            (Landed 'F4.T4' 'F4' 600 9), (Landed 'F4.T5' 'F4' 600 11),
            (Togo 'F4.T6' 'F4' 80 @()), (Togo 'F4.T7' 'F4' 80 @()), (Togo 'F4.T8' 'F4' 80 @()),
            # F5: the chain DECIDES the date and is itself summed from two scales - half its rows at 80 and half at
            # 600, the shape a reprice that stopped halfway leaves behind. That is the one case the date can be wrong,
            # so it is dated off the chain but marked soft and flagged. 20 landed in 24 h is 0.833 task/h priced at
            # the 340 min mean of the eight rows to go = 283 min/h, so the rate would say 576 min while the chain says 2720.
            # The landed rows are all at 600 here as they are in F4, which no longer decides anything: nothing a
            # landed row is priced at reaches the floor, so F4 - whose to-go rows are one scale - keeps its date.
            (Landed 'F5.T1' 'F5' 600 1), (Landed 'F5.T2' 'F5' 600 2), (Landed 'F5.T3' 'F5' 600 3),
            (Landed 'F5.T4' 'F5' 600 4), (Landed 'F5.T5' 'F5' 600 5), (Landed 'F5.T6' 'F5' 600 6),
            (Landed 'F5.T7' 'F5' 600 7), (Landed 'F5.T8' 'F5' 600 8), (Landed 'F5.T9' 'F5' 600 9),
            (Landed 'F5.T10' 'F5' 600 10), (Landed 'F5.T11' 'F5' 600 11), (Landed 'F5.T12' 'F5' 600 12),
            (Landed 'F5.T13' 'F5' 600 13), (Landed 'F5.T14' 'F5' 600 14), (Landed 'F5.T15' 'F5' 600 15),
            (Landed 'F5.T16' 'F5' 600 16), (Landed 'F5.T17' 'F5' 600 17), (Landed 'F5.T18' 'F5' 600 18),
            (Landed 'F5.T19' 'F5' 600 19), (Landed 'F5.T20' 'F5' 600 20),
            (Togo 'F5.T21' 'F5' 80 @()), (Togo 'F5.T22' 'F5' 80 @('F5.T21')), (Togo 'F5.T23' 'F5' 80 @('F5.T22')),
            (Togo 'F5.T24' 'F5' 80 @('F5.T23')), (Togo 'F5.T25' 'F5' 600 @('F5.T24')),
            (Togo 'F5.T26' 'F5' 600 @('F5.T25')), (Togo 'F5.T27' 'F5' 600 @('F5.T26')),
            (Togo 'F5.T28' 'F5' 600 @('F5.T27')),
            # F6: a chain of three rows, one of them 7.5x the others. Too short to tell a second scale from a row
            # that is genuinely bigger - a suites run or an owner gate - so it is dated rather than refused.
            (Landed 'F6.T1' 'F6' 600 3), (Landed 'F6.T2' 'F6' 600 5), (Landed 'F6.T3' 'F6' 600 7),
            (Togo 'F6.T4' 'F6' 80 @()), (Togo 'F6.T5' 'F6' 600 @('F6.T4')), (Togo 'F6.T6' 'F6' 80 @('F6.T5')))
    }
    $fdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $fr '.streams\tasks.json') -Encoding utf8
    # All six in focus, so each is worked and dated from its own history: the cases below test that per-group rate.
    # The focus-order cases further down narrow the focus and re-read the same board.
    $fcfg = Join-Path $fr '.streams\config.json'
    function Set-FcFocus([string[]] $ids) { @{ focus = @{ groups = @($ids) } } | ConvertTo-Json -Depth 5 | Set-Content $fcfg -Encoding utf8 }
    Set-FcFocus @('F1', 'F2', 'F3', 'F4', 'F5', 'F6')
    $fj = & "$S\Get-StreamStatus.ps1" -Repo $fr -Json | ConvertFrom-Json
    $f1 = @($fj.groups | Where-Object { $_.id -eq 'F1' })[0].forecast
    $f2 = @($fj.groups | Where-Object { $_.id -eq 'F2' })[0].forecast
    $f3 = @($fj.groups | Where-Object { $_.id -eq 'F3' })[0].forecast
    Case 'a group is dated from its own measured delivery' ([math]::Abs([int]$f1.predictedMinutes - 360) -le 2) "F1 predicted $($f1.predictedMinutes), expected 360"
    Case 'the predicted date is the predicted minutes from now' ([math]::Abs((([datetime]::Parse($f1.predictedAt, $null, [Globalization.DateTimeStyles]::AdjustToUniversal)) - $utc).TotalMinutes - [int]$f1.predictedMinutes) -le 2) "F1 predictedAt $($f1.predictedAt)"
    Case 'focus groups are dated separately, not off one board rate' ([int]$f1.predictedMinutes -ne [int]$f3.predictedMinutes) 'F1 and F3 got the same date'
    # F2 is in focus but has never landed anything. Its own rate cannot date it, so the FOCUS POOL does: the 20 focus
    # rows to go at the six groups' combined 37/24 task/h = 778 min. Before the pool it was undated.
    Case 'a focus group with no landing of its own is dated from the focus pool' ($null -eq $f2.ownPredictedMinutes -and [math]::Abs([int]$f2.predictedMinutes - 778) -le 2 -and [string]$f2.basis -match '^focus pool') "F2 own $($f2.ownPredictedMinutes) predicted $($f2.predictedMinutes) basis '$($f2.basis)'"
    Case 'the dependency chain floors the date' ([int]$f3.predictedMinutes -eq 1800 -and [string]$f3.basis -match 'dependency chain') "F3 predicted $($f3.predictedMinutes) basis '$($f3.basis)'"
    Case 'work left counts only unlanded tasks' ([int]$f1.remainingMinutes -eq 100 -and [int]$f3.remainingMinutes -eq 1800) "F1 $($f1.remainingMinutes) F3 $($f3.remainingMinutes)"
    # A freshly released focus group with no landing of its own, on a board that landed 60 rows in two days, is dated
    # from BOARD capacity; and a group released 10 h ago divides its 24 h window's landings by 10 h, not 24
    # (kit item IN-20261021171626-78c7).
    $bcr = Join-Path $Scratch 'bcrepo'
    New-Item -ItemType Directory -Path $bcr -Force | Out-Null
    git -C $bcr init -q -b main; git -C $bcr config user.email t@t; git -C $bcr config user.name t; Grant-GitPolicy $bcr
    Set-Content (Join-Path $bcr 'x.txt') 'x'; git -C $bcr add -A; git -C $bcr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $bcr | Out-Null
    $bcTasks = [System.Collections.Generic.List[object]]::new()
    foreach ($k in 1..60) { $bcTasks.Add((Landed "B1.T$k" 'B1' 30 (0.8 * $k))) }
    foreach ($k in 1..5) { $t = Togo "B2.T$k" 'B2' 60 @(); $t.history[0].at = $utc.AddHours(-1).ToString('yyyy-MM-ddTHH:mm:ssZ'); $bcTasks.Add($t) }
    foreach ($k in 1..3) { $bcTasks.Add((Landed "B3.T$k" 'B3' 30 (2 * $k))) }
    $bcTasks.Add((Togo 'B3.T4' 'B3' 30 @()))
    @{ groups = @(
            @{ id = 'B1'; name = 'busy'; state = 'closed'; origin = 'plan'; scope = @{ include = @('FEAT-B1') } }
            @{ id = 'B2'; name = 'fresh'; state = 'released'; origin = 'plan'; releasedAt = $utc.AddHours(-1).ToString('yyyy-MM-ddTHH:mm:ssZ'); scope = @{ include = @('FEAT-B2') } }
            @{ id = 'B3'; name = 'young'; state = 'released'; origin = 'plan'; releasedAt = $utc.AddHours(-10).ToString('yyyy-MM-ddTHH:mm:ssZ'); scope = @{ include = @('FEAT-B3') } })
        tasks = @($bcTasks) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $bcr '.streams\tasks.json') -Encoding utf8
    @{ focus = @{ groups = @('B2') } } | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $bcr '.streams\config.json') -Encoding utf8
    $bc2 = @((& "$S\Get-StreamStatus.ps1" -Repo $bcr -Json | ConvertFrom-Json).groups | Where-Object { $_.id -eq 'B2' })[0].forecast
    Case 'a fresh focus group with no own landing is dated from board capacity' ($null -ne $bc2.predictedMinutes -and [int]$bc2.predictedMinutes -gt 0 -and [int]$bc2.predictedMinutes -le 4320 -and [string]$bc2.basis -match 'board capacity') "B2 predicted $($bc2.predictedMinutes) basis '$($bc2.basis)'"
    @{ focus = @{ groups = @('B3') } } | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $bcr '.streams\config.json') -Encoding utf8
    $bc3 = @((& "$S\Get-StreamStatus.ps1" -Repo $bcr -Json | ConvertFrom-Json).groups | Where-Object { $_.id -eq 'B3' })[0].forecast
    Case 'a group delivery window is clamped to the hours since its release' ([math]::Abs([double]$bc3.tasksPerHour - 0.3) -le 0.01 -and [string]$bc3.basis -match 'clamped') "B3 task/h $($bc3.tasksPerHour) basis '$($bc3.basis)'"
    # The same board stopped 4 h ago and still stopped: the trailing silence is not taken out as outage, so the basis
    # says the rate is diluted by it; a board that is working says nothing (kit item IN-20261021163957-beeb).
    $bcKeep = Get-Content -Raw (Join-Path $bcr '.streams\tasks.json')
    $bcStop = $bcKeep | ConvertFrom-Json -AsHashtable
    foreach ($t in $bcStop.tasks) { foreach ($h in $t.history) { $h.at = ([datetime]::Parse($h.at, $null, [Globalization.DateTimeStyles]::AdjustToUniversal)).AddHours(-4).ToString('yyyy-MM-ddTHH:mm:ssZ') } }
    $bcStop | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $bcr '.streams\tasks.json') -Encoding utf8
    @{ focus = @{ groups = @('B2') } } | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $bcr '.streams\config.json') -Encoding utf8
    $bcS = @((& "$S\Get-StreamStatus.ps1" -Repo $bcr -Json | ConvertFrom-Json).groups | Where-Object { $_.id -eq 'B2' })[0].forecast
    Set-Content (Join-Path $bcr '.streams\tasks.json') $bcKeep -Encoding utf8 -NoNewline
    Case 'a stop still running is named in the forecast basis' ([string]$bcS.basis -match 'silent for 4(\.\d)? h' -and [string]$bcS.basis -match 'diluted' -and [string]$bc2.basis -notmatch 'silent for') "stopped basis '$($bcS.basis)' working basis '$($bc2.basis)'"
    # The same board with every landing older than the widest window: no capacity anywhere, so the focus is undated and
    # the group queued behind it is undated and named.
    $bcOld = Get-Content -Raw (Join-Path $bcr '.streams\tasks.json') | ConvertFrom-Json -AsHashtable
    foreach ($t in $bcOld.tasks) { if ($t.state -eq 'integrated') { $t.history[0].at = $utc.AddHours(-300).ToString('yyyy-MM-ddTHH:mm:ssZ') } }
    $bcOld | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $bcr '.streams\tasks.json') -Encoding utf8
    @{ focus = @{ groups = @('B2') } } | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $bcr '.streams\config.json') -Encoding utf8
    $uj = & "$S\Get-StreamStatus.ps1" -Repo $bcr -Json | ConvertFrom-Json
    $u2 = @($uj.groups | Where-Object { $_.id -eq 'B2' })[0].forecast; $u3 = @($uj.groups | Where-Object { $_.id -eq 'B3' })[0].forecast
    Case 'a focus on a board that delivered nothing in the widest window gets no date' ($null -eq $u2.predictedMinutes -and [string]$u2.basis -match '168') "B2 basis '$($u2.basis)'"
    Case 'groups queued behind an undated focus are undated and named' ($null -eq $u3.predictedMinutes -and [string]$u3.basis -match 'B2 has no date' -and @($uj.forecast.groupsWithoutDate) -contains 'B2' -and @($uj.forecast.groupsWithoutDate) -contains 'B3') "B3 basis '$($u3.basis)' undated $(@($uj.forecast.groupsWithoutDate) -join ',')"
    $bcpg = Join-Path $Scratch 'status-forecast-undated.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $bcr -Session status-fc -Out $bcpg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    Case 'the page shows the undated group as undated' ((Get-Content -Raw $bcpg) -match 'no date') 'undated group not shown as undated'
    $f1p = @($fj.groups | Where-Object { $_.id -eq 'F1' })[0].phases
    Case 'the rate prices builder work only: gate and integration rows are phases, not minutes' ([int]$f1.remainingMinutes -eq 100 -and [int]$f1.floorMinutes -eq 100 -and [int]$f1.ownPredictedMinutes -eq 360 -and [int]$f1p.ownerGates.count -eq 1 -and @($f1p.ownerGates.ids) -contains 'F1.G1' -and [string]$f1p.rateCovers -eq 'builder and author work only' -and [string]$f1p.tier2.state -eq 'pending') "F1 remain $($f1.remainingMinutes) floor $($f1.floorMinutes) own $($f1.ownPredictedMinutes) gates $($f1p.ownerGates.count) tier2 $($f1p.tier2.state)"
    # A Tier 2 run whose process died is abandoned, not pending: the phases line says so, and the fix round reads
    # unknown BECAUSE the last run was abandoned (kit item IN-20261019194343-5cfc). The record is removed after.
    $fcRuns = Join-Path $fr '.streams\suites\runs'; New-Item -ItemType Directory -Force $fcRuns | Out-Null
    @{ id = 'run-F2-1'; group = 'F2'; tier = '2'; status = 'abandoned'; startedAt = $utc.AddHours(-3).ToString('yyyy-MM-ddTHH:mm:ssZ') } | ConvertTo-Json | Set-Content (Join-Path $fcRuns 'run-F2-1.json') -Encoding utf8
    $fcAb = @((& "$S\Get-StreamStatus.ps1" -Repo $fr -Json | ConvertFrom-Json).groups | Where-Object { $_.id -eq 'F2' })[0].phases
    Remove-Item -LiteralPath (Join-Path $fcRuns 'run-F2-1.json') -Force
    Case 'an abandoned Tier 2 run reads abandoned, and the fix round unknown because of it' ([string]$fcAb.tier2.state -eq 'abandoned' -and [string]$fcAb.tier2.run -eq 'run-F2-1' -and [string]$fcAb.fixRound.state -eq 'unknown' -and [string]$fcAb.fixRound.reason -eq 'last run abandoned') "tier2 $($fcAb.tier2.state) run $($fcAb.tier2.run) fix $($fcAb.fixRound.state) reason '$($fcAb.fixRound.reason)'"
    # The owner's Tier 2 hold (kit item IN-20261019194753-16ca) is read from suites\tier2-hold.json: a held group
    # reads 'held' with the hold's reason, a group the hold does not name stays pending, and the page names it.
    $fcHoldFile = Join-Path $fr '.streams\suites\tier2-hold.json'
    @{ since = $utc.AddHours(-2).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'plan-x'; reason = 'wait for fixes, builders stopped'; item = 'IN-1'; groups = @('F1') } | ConvertTo-Json | Set-Content $fcHoldFile -Encoding utf8
    $fcHj = & "$S\Get-StreamStatus.ps1" -Repo $fr -Json | ConvertFrom-Json
    $fcH1 = @($fcHj.groups | Where-Object { $_.id -eq 'F1' })[0].phases; $fcH2 = @($fcHj.groups | Where-Object { $_.id -eq 'F2' })[0].phases
    $fcHPg = Join-Path $fr 'hold-status.html'; [void](& "$S\Build-StatusPage.ps1" -Repo $fr -Session kit-hold -Out $fcHPg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $fcHPage = Get-Content -LiteralPath $fcHPg -Raw
    Remove-Item -LiteralPath $fcHoldFile -Force
    Case 'an owner hold on Tier 2 reads held, only for the groups it names, and the page says so' ([string]$fcH1.tier2.state -eq 'held' -and [string]$fcH1.tier2.hold.reason -eq 'wait for fixes, builders stopped' -and [string]$fcH1.fixRound.state -eq 'unknown' -and [string]$fcH2.tier2.state -eq 'pending' -and $fcHPage -match 'held by the owner since \d\d:\d\d [A-Z]+ \(wait for fixes, builders stopped\)') "F1 $($fcH1.tier2.state) '$($fcH1.tier2.hold.reason)' F2 $($fcH2.tier2.state) page match $($fcHPage -match 'held by the owner')"
    # A group whose builder work has all landed but whose gate or integration row is still open is not 'finished':
    # Progress counts those rows as to go, so the date says what is left (kit item IN-20261020100753-48cc).
    $fcTasksFile = Join-Path $fr '.streams\tasks.json'; $fcTasksText = Get-Content -LiteralPath $fcTasksFile -Raw
    $fcHeldDoc = $fcTasksText | ConvertFrom-Json -AsHashtable
    $fcT5 = @($fcHeldDoc.tasks | Where-Object { $_.id -eq 'F1.T5' })[0]; $fcT5.state = 'integrated'
    $fcT5.history += @{ at = $utc.AddHours(-1).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'integ-1'; to = 'integrated'; note = 'applied' }
    $fcHeldDoc | ConvertTo-Json -Depth 20 | Set-Content $fcTasksFile -Encoding utf8
    $fcHeldA = @((& "$S\Get-StreamStatus.ps1" -Repo $fr -Json | ConvertFrom-Json).groups | Where-Object { $_.id -eq 'F1' })[0].forecast
    @($fcHeldDoc.tasks | Where-Object { $_.id -eq 'F1.T900' })[0].state = 'building'
    $fcHeldDoc | ConvertTo-Json -Depth 20 | Set-Content $fcTasksFile -Encoding utf8
    $fcHeldB = @((& "$S\Get-StreamStatus.ps1" -Repo $fr -Json | ConvertFrom-Json).groups | Where-Object { $_.id -eq 'F1' })[0].forecast
    $fcHeldText = (& "$S\Get-StreamStatus.ps1" -Repo $fr) -join "`n"
    $fcHeldPg = Join-Path $fr 'held-status.html'; [void](& "$S\Build-StatusPage.ps1" -Repo $fr -Session kit-held -Out $fcHeldPg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $fcHeldPage = Get-Content -LiteralPath $fcHeldPg -Raw
    Set-Content -LiteralPath $fcTasksFile -Value $fcTasksText -NoNewline -Encoding utf8
    Case 'a group with only gate or integration rows open says what is left, not finished' ([int]$fcHeldA.predictedMinutes -eq 0 -and [int]$fcHeldA.heldOpen -eq 2 -and [string]$fcHeldA.heldLabel -eq 'build done; 2 integration/gate left' -and [string]$fcHeldB.heldLabel -eq 'build done; Tier 2 run in flight; 1 gate(s) open' -and $fcHeldText -match 'F1 \S+ build done; Tier 2 run in flight; 1 gate\(s\) open' -and $fcHeldText -notmatch 'F1 \S+ finished' -and $fcHeldPage -match 'build done; Tier 2 run in flight') "A '$($fcHeldA.heldLabel)' ($($fcHeldA.predictedMinutes), $($fcHeldA.heldOpen)) B '$($fcHeldB.heldLabel)' text match $($fcHeldText -match 'F1 \S+ build done') page match $($fcHeldPage -match 'build done; Tier 2 run in flight')"
    $f4 = @($fj.groups | Where-Object { $_.id -eq 'F4' })[0].forecast
    $f5 = @($fj.groups | Where-Object { $_.id -eq 'F5' })[0].forecast
    # F4's OWN date: the focus pool (778) then caps it, which is the next case.
    Case 'a reprice does not pull the date in: the rate is counted in tasks' ([math]::Abs([int]$f4.ownPredictedMinutes - 864) -le 20) "F4 own $($f4.ownPredictedMinutes), expected about 864 (summing landed estimates gives 115)"
    Case 'a focus group is never dated later than the focus pool' ([math]::Abs([int]$f4.predictedMinutes - 778) -le 2 -and [string]$f4.basis -match 'focus pool') "F4 predicted $($f4.predictedMinutes) basis '$($f4.basis)'"
    Case 'the counted rate and the mean it is priced at are both reported' ([math]::Abs([double]$f4.tasksPerHour - 0.208) -le 0.01 -and [math]::Abs([double]$f4.meanTogoMinutes - 80) -le 0.1) "F4 $($f4.tasksPerHour) task/h at $($f4.meanTogoMinutes) min"
    Case 'a landed-to-to-go gap is still reported with both medians' ([double]$f4.scaleSkew -ge 7 -and [int]$f4.landedMedianMinutes -eq 600 -and [int]$f4.togoMedianMinutes -eq 80) "F4 skew $($f4.scaleSkew) landed $($f4.landedMedianMinutes) togo $($f4.togoMedianMinutes)"
    # A landed row is priced at 0 in the chain, so a landed-to-to-go gap CANNOT make the date wrong and must not
    # suppress it. F4's own to-go rows are all 80: one scale, and it keeps its date despite a 7.5x skew.
    Case 'a landed-to-to-go gap alone does not suppress the date' (-not $f4.scaleSplit -and $null -ne $f4.predictedMinutes) "F4 split $($f4.scaleSplit) predicted $($f4.predictedMinutes)"
    # Until 2026-10-03 F5 got NO date. That refusal fired on ordinary variety on the live board (G3's chain, 8-255 min
    # rows, 4.48x) and left the owner's top group undated, so a split chain is now DATED off the chain sum and
    # marked soft, with a flag naming the split.
    Case 'a chain summed from two scales is dated off the chain, marked SOFT' ([int]$f5.predictedMinutes -eq 2720 -and $f5.softDate -eq $true -and [string]$f5.basis -match 'SOFT DATE' -and [string]$f5.basis -match 'two clusters' -and [double]$f5.chainSplitRatio -ge 7) "F5 predicted $($f5.predictedMinutes) soft $($f5.softDate) ratio $($f5.chainSplitRatio) basis '$($f5.basis)'"
    Case 'a soft date is flagged, not silent' (@($fj.flags | Where-Object { $_ -match '^group F5 has a SOFT predicted finish' }).Count -eq 1 -and @($fj.flags | Where-Object { $_ -match '^group F[1346] has a SOFT' }).Count -eq 0) "flags: $(@($fj.flags) -join ' | ')"
    Case 'the split is measured on the chain rows, not on the whole group' ([int]$f5.chainRows -eq 8) "F5 chainRows $($f5.chainRows), expected the 8 unlanded rows on the chain"
    Case 'one scale still gets its date, so the refusal is not blanket' ($null -ne $f1.predictedMinutes -and -not $f1.scaleSplit -and $null -ne $f3.predictedMinutes) "F1 $($f1.predictedMinutes) split $($f1.scaleSplit), F3 $($f3.predictedMinutes)"
    $f6 = @($fj.groups | Where-Object { $_.id -eq 'F6' })[0].forecast
    Case 'a chain too short to tell a scale from a big row is dated, not refused' ($null -ne $f6.predictedMinutes -and -not $f6.scaleSplit) "F6 predicted $($f6.predictedMinutes) split $($f6.scaleSplit) rows $($f6.chainRows)"
    # F5 (soft, 2720, its chain floor) is the latest dated group, ahead of F3 (1800): focus groups run concurrently,
    # so the board takes the max, never the sum.
    Case 'with every group in focus the board date is the latest group date, not a sum' ([int]$fj.forecast.predictedMinutes -eq [int]$f5.predictedMinutes -and $fj.forecast.drivenBy -eq 'F5' -and [int]$f5.predictedMinutes -gt [int]$f3.predictedMinutes) "board $($fj.forecast.predictedMinutes) by $($fj.forecast.drivenBy)"
    # FOCUS ORDER (kit item IN-20261009005127-d504). The focus rule freezes every open group that is not in focus, so its
    # own rate measures the freeze: on 2026-10-08 G6 read 0.74 min/h and dated the board 14 Aug 2027. Same board, focus
    # F1 alone: F1 lands 4/24 task/h and finishes in 360 min; F2..F6 queue behind it in board order, each priced at that
    # rate times its own rows to go: F2 2 rows = +720 -> 1080 (it has never landed, and is dated, not left undated or
    # priced at its own zero rate); F3 3 rows -> 2160 (its 1800 chain floor no longer binds); F4 -> 3240; F5 8 rows ->
    # 6120; F6 -> 7200. The board date is F6's sequential finish.
    Set-FcFocus @('F1')
    $qj = & "$S\Get-StreamStatus.ps1" -Repo $fr -Json | ConvertFrom-Json
    $q = @{}; foreach ($g in $qj.groups) { $q[[string]$g.id] = $g.forecast }
    Case 'a frozen group with no landing is queued after the focus at the focus rate' ($q['F2'].dating -eq 'queued' -and [math]::Abs([int]$q['F2'].predictedMinutes - 1080) -le 3 -and [string]$q['F2'].basis -match '^queued behind F1') "F2 $($q['F2'].dating) $($q['F2'].predictedMinutes) '$($q['F2'].basis)'"
    Case 'queued groups finish one after another in board order' (([int]$q['F3'].predictedMinutes - 2160) -in -3..3 -and ([int]$q['F4'].predictedMinutes - 3240) -in -3..3 -and ([int]$q['F5'].predictedMinutes - 6120) -in -3..3 -and ([int]$q['F6'].predictedMinutes - 7200) -in -3..3) "F3 $($q['F3'].predictedMinutes) F4 $($q['F4'].predictedMinutes) F5 $($q['F5'].predictedMinutes) F6 $($q['F6'].predictedMinutes)"
    Case 'a queued group is priced at the focus rate, not its own' ([math]::Abs([double]$q['F6'].tasksPerHour - 0.167) -le 0.002 -and [math]::Abs([double]$q['F6'].ownTasksPerHour - 0.125) -le 0.002) "F6 $($q['F6'].tasksPerHour) task/h own $($q['F6'].ownTasksPerHour)"
    Case 'the board date is the last queued group, and the board rate is the focus rate' ([int]$qj.forecast.predictedMinutes -eq [int]$q['F6'].predictedMinutes -and $qj.forecast.drivenBy -eq 'F6' -and [math]::Abs([double]$qj.forecast.ratePerHour - [double]$q['F1'].ratePerHour) -le 0.01) "board $($qj.forecast.predictedMinutes) by $($qj.forecast.drivenBy) rate $($qj.forecast.ratePerHour)"
    # A focus that has never landed anything gives no capacity to price the queue at, so the queue is undated and named.
    Set-FcFocus @('F2')
    $uj = & "$S\Get-StreamStatus.ps1" -Repo $fr -Json | ConvertFrom-Json
    $u2 = @($uj.groups | Where-Object { $_.id -eq 'F2' })[0].forecast; $u3 = @($uj.groups | Where-Object { $_.id -eq 'F3' })[0].forecast
    # Since kit item IN-20261021171626-78c7 a focus with no landing of its own is priced at BOARD capacity while the
    # board landed anything in the widest window; the undated cases moved to the bcrepo board below, which has none.
    Case 'a focus that has never delivered is dated from board capacity' ($null -ne $u2.predictedMinutes -and [string]$u2.basis -match 'board capacity') "F2 basis '$($u2.basis)'"
    # The no-session demand counts the focus set only (kit item IN-20261009040231-3d7c): 20 rows are planned on this
    # board but only F2's 2 can be taken, so "20 tasks waiting for author" was a false alarm about frozen groups.
    $wa = @($uj.flags | Where-Object { "$_" -match 'tasks waiting for author' })
    Case 'the waiting-for-author flag counts only the focus set''s planned rows' ($wa.Count -eq 1 -and "$($wa[0])" -match '^2 tasks waiting for author') ($uj.flags -join ' | ')
    # The focus stays on F2 (undated) for the page cases below, which need an undated group on the page.
    # An OUTAGE is not delivery time. On 2026-10-01 every session was silent from about 23:15Z to 15:35Z, 16 h of a 48 h
    # window, and G1 read 18 h for 173 min of work. Own board, because activity is read board-wide: four landings at
    # 22, 21.5, 2 and 1.5 h ago leave a 19.5 h gap, of which 19.5 - 2 = 17.5 h is outage (the two 30 min gaps are under
    # the 120 min limit), so the rate divides by 6.5 live hours, not 24. Three parallel rows of 100 min to go: 4 / 6.5
    # task/h at 100 min = 292.5 min, where the wall-clock rate said 1800. Parallel so the 100 min chain floor does not bind. A status tick inside the
    # gap is not a session delivering, so it must not split the outage.
    $orr = Join-Path $Scratch 'outrepo'
    New-Item -ItemType Directory -Path $orr -Force | Out-Null
    git -C $orr init -q -b main; git -C $orr config user.email t@t; git -C $orr config user.name t
    Set-Content (Join-Path $orr 'x.txt') 'x'; git -C $orr add -A; git -C $orr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $orr | Out-Null
    $oTogo = Togo 'O1.T5' 'O1' 100 @()
    $oTogo.history += @{ at = $utc.AddHours(-10).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'status-o'; to = 'planned'; note = 'watchdog note' }
    $odoc = @{ groups = @(@{ id = 'O1'; name = 'outage'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-O') } })
        tasks = @((Landed 'O1.T1' 'O1' 100 22), (Landed 'O1.T2' 'O1' 100 21.5), (Landed 'O1.T3' 'O1' 100 2), (Landed 'O1.T4' 'O1' 100 1.5), $oTogo, (Togo 'O1.T6' 'O1' 100 @()), (Togo 'O1.T7' 'O1' 100 @())) }
    $odoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $orr '.streams\tasks.json') -Encoding utf8
    $o1 = @((& "$S\Get-StreamStatus.ps1" -Repo $orr -Json | ConvertFrom-Json).groups)[0].forecast
    Case 'an outage is taken out of the window the rate divides by' ([math]::Abs([double]$o1.outageHours - 17.5) -le 0.05 -and [math]::Abs([double]$o1.liveHours - 6.5) -le 0.05) "O1 outage $($o1.outageHours) live $($o1.liveHours)"
    Case 'the date comes from live hours, not wall-clock hours' ([math]::Abs([int]$o1.predictedMinutes - 292) -le 3 -and [string]$o1.basis -match 'outage') "O1 predicted $($o1.predictedMinutes), expected about 292; basis '$($o1.basis)'"
    Case 'a steady board has no outage to take out' ([double]$f1.outageHours -eq 0 -and [double]$f1.liveHours -eq 24) "F1 outage $($f1.outageHours) live $($f1.liveHours)"
    $fst = & "$S\Get-StreamStatus.ps1" -Repo $fr
    Case 'the forecast keeps the terminal at 6 lines' (@($fst).Count -eq 6) ($fst -join ' / ')
    # One 'fin ' per group plus one for the board, counted from the fixture rather than hardcoded: the assertion used to
    # read -eq 5, which was three groups plus the board, so adding a forecast fixture group failed a case about nothing.
    Case 'the terminal groups line carries a finish per group' ((([string]$fst[0] -split 'fin ').Count - 1) -eq (@($fj.groups).Count + 1)) ([string]$fst[0])
    $fpg = Join-Path $Scratch 'status-forecast.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $fr -Session status-fc -Out $fpg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $fhtml = Get-Content -Raw $fpg
    Case 'the page has a predicted finish column' ($fhtml -match '<th>Predicted finish</th>') 'no Predicted finish column'
    # Owner ruling (kit item IN-20261019004254-2880): a finish date names the local zone. The focus is F2 here, which
    # is undated and so dates nothing; a page built with F1 as focus has dated cells to check.
    Set-FcFocus @('F1')
    $lpg = Join-Path $Scratch 'status-forecast-local.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $fr -Session status-fc -Out $lpg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $lhtml = Get-Content -Raw $lpg
    Set-FcFocus @('F2')
    Case 'LOCAL-TIME: predicted finish cells name the local zone' (($lhtml -match '<b>\w{3} \d\d \w{3} \d\d:\d\d [A-Za-z]{2,6}</b>') -and ($lhtml -notmatch '<b>\w{3} \d\d \w{3} \d\d:\d\d</b>')) ('a finish date lacks the local zone: ' + ((([regex]::Matches($lhtml, '<b>[^<]{8,30}</b>')) | ForEach-Object Value) -join ' ; '))
    Case 'the page says how the prediction is made' ($fhtml -match 'How the predicted finish is worked out') 'method panel missing'
    Case 'the page says the categories are dated in focus order' ($fhtml -match 'In focus order' -and $fhtml -match 'last queued category') 'focus-order notes missing'
    Remove-Item $fcfg
    # Category order: a session claims from the OWNER'S group order first, and only falls to a later group when the
    # earlier one has nothing it can take. Before 2026-09-30 the only keys were integration-fix, longest chain and
    # board order, so with all six groups released at once every session spread across all six and no category ever
    # finished first. A third throwaway board is used because the order has to be exact: C1 holds two small tasks,
    # C2 holds a long serial chain (the old critical-path key would take C2 first) plus one integration fix.
    $cr = Join-Path $Scratch 'catrepo'
    New-Item -ItemType Directory -Path $cr -Force | Out-Null
    git -C $cr init -q -b main; git -C $cr config user.email t@t; git -C $cr config user.name t; Grant-GitPolicy $cr
    Set-Content (Join-Path $cr 'x.txt') 'x'; git -C $cr add -A; git -C $cr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $cr | Out-Null
    function CTask([string] $id, [string] $g, [string] $state, [int] $est, [string[]] $deps, [string] $origin) {
        $t = @{ id = $id; group = $g; title = $id; why = @('AC-1'); kind = 'code'; writeSet = @("$id.txt"); dependsOn = @($deps)
                estMinutes = $est; state = $state; claim = $null
                artifacts = @{ ticket = ".streams\tickets\$id.md"; grader = ".streams\graders\$id.ps1"; patch = $null; verdict = $null }
                history = @(@{ at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'plan-1'; to = $state; note = 'fixture' }) }
        if ($origin) { $t.origin = $origin }
        $t
    }
    $cdoc = @{
        groups = @(
            @{ id = 'C1'; name = 'first category'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-1') } }
            @{ id = 'C2'; name = 'second category'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-2') } })
        tasks = @(
            (CTask 'C1.S1' 'C1' 'ticketed' 5 @() ''),
            (CTask 'C1.S2' 'C1' 'ticketed' 5 @() ''),
            (CTask 'C1.P'  'C1' 'planned'  5 @() ''),
            (CTask 'C2.L1' 'C2' 'ticketed' 60 @() ''),
            (CTask 'C2.L2' 'C2' 'ticketed' 60 @('C2.L1') ''),
            (CTask 'C2.FIX' 'C2' 'ticketed' 10 @() 'integration'),
            (CTask 'C2.P'  'C2' 'planned' 100 @() ''))
    }
    $cdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    # FOCUS (spec 2026-10-05 3.1): C1 is the focus group, so C2's fix row and its long chain wait for C2's turn.
    $cb1 = & "$S\Claim-Task.ps1" -Repo $cr -Role build -Session build-c1 | ConvertFrom-Json
    Case 'build claims the focus group first; a later-group fix waits for its group' ($cb1.id -eq 'C1.S1') $cb1.id
    $cb2 = & "$S\Claim-Task.ps1" -Repo $cr -Role build -Session build-c2 | ConvertFrom-Json
    Case 'the focus group is drained in order' ($cb2.id -eq 'C1.S2') $cb2.id
    $cb3 = & "$S\Claim-Task.ps1" -Repo $cr -Role build -Session build-c3
    Case 'a later category is NOT taken while the earlier one is open (focus)' ($cb3 -eq 'NONE') "$cb3"
    $ca1 = & "$S\Claim-Task.ps1" -Repo $cr -Role author -Session author-c1 | ConvertFrom-Json
    Case 'the author tickets in category order too' ($ca1.id -eq 'C1.P') $ca1.id

    # Focus (spec 3.1): the focus group is the first unclosed group in board order; the focus SET is every row whose
    # effective group rank (Get-EffectiveGroupRank) is the focus group's. A later-group root that an earlier-group
    # row depends on is in the set; a later-group row nobody earlier needs is not.
    . "$S\lib\Streams.ps1"
    $fdoc = J $cr
    Case 'focus group is the first unclosed group' ((Get-FocusGroup $fdoc) -eq 'C1')
    $fset = Get-FocusSet $fdoc
    Case 'focus set holds the focus group rows and not later rows' ($fset.Contains('C1.S1') -and $fset.Contains('C1.P') -and -not $fset.Contains('C2.L1') -and -not $fset.Contains('C2.P')) ($fset -join ',')
    $fdoc2 = J $cr
    $fdoc2.tasks += (CTask 'C1.D' 'C1' 'planned' 5 @('C2.P') '')
    $fdoc2 | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $fset2 = Get-FocusSet (J $cr)
    Case 'a later-group root an earlier row depends on is in the focus set' ($fset2.Contains('C2.P') -and -not $fset2.Contains('C2.L1')) ($fset2 -join ',')
    $fdoc3 = J $cr; foreach ($g in $fdoc3.groups) { $g.state = 'closed' }
    Case 'every group closed: no focus group, empty focus set' ($null -eq (Get-FocusGroup $fdoc3) -and (Get-FocusSet $fdoc3).Count -eq 0)
    # OWNER-SET FOCUS (owner ruling 2026-10-06): .streams\config.json focus.groups names the focus group(s). C1 is open,
    # yet the owner names C2: C2's rows are the set (C2.P too, although frozen C1.D waits on it), every C1 row is frozen,
    # and the build selector offers C2 only. Two groups read in board order. An empty list, or a list whose groups are
    # all closed or unknown, is the automatic rule, and the source says so.
    . "$S\lib\Inbox.ps1"
    $cP = Get-StreamPaths $cr
    $cfgF = Join-Path $cr '.streams\config.json'
    Set-Content -LiteralPath $cfgF -Encoding utf8 -Value '{ "focus": { "groups": ["C2"] } }'
    $fo = Get-FocusGroups (J $cr) $cP
    $fsetC = Get-FocusSet (J $cr) $cP
    Case 'owner focus: config names C2 while C1 is open, so C2 is the focus and every C1 row is frozen' ($fo.source -eq 'config' -and (@($fo.groups) -join ',') -eq 'C2' -and $fsetC.Contains('C2.L1') -and $fsetC.Contains('C2.P') -and $fsetC.Contains('C2.FIX') -and -not $fsetC.Contains('C1.S1') -and -not $fsetC.Contains('C1.P') -and -not $fsetC.Contains('C1.D')) "src=$($fo.source) groups=$($fo.groups -join ',') set=$($fsetC -join ',')"
    $clC = Get-Claimable $cP (J $cr) 'build'
    Case 'owner focus: the build selector offers the named group only, labelled from the config' ((@($clC.ids) -contains 'C2.FIX') -and (@($clC.ids) -contains 'C2.L1') -and -not (@($clC.ids) | Where-Object { $_ -like 'C1.*' }) -and $clC.focusGroup -eq 'C2' -and $clC.focusSource -eq 'config') "ids=$($clC.ids -join ',') focus=$($clC.focusGroup) src=$($clC.focusSource)"
    Set-Content -LiteralPath $cfgF -Encoding utf8 -Value '{ "focus": { "groups": ["C2", "C1"] } }'
    $fo2 = Get-FocusGroups (J $cr) $cP
    # Owner ruling 2026-10-14: the list is read in the order it is WRITTEN (the priority order), not re-sorted to board order.
    Case 'owner focus: two groups are read in written order and labelled C2+C1' ((@($fo2.groups) -join ',') -eq 'C2,C1' -and (Get-FocusLabel (J $cr) $cP) -eq 'C2+C1' -and (Get-FocusGroup (J $cr) $cP) -eq 'C2' -and (Get-FocusSet (J $cr) $cP).Contains('C1.S1')) "groups=$($fo2.groups -join ',')"
    $pr2 = Get-PriorityRankMap (J $cr) $cP
    Case 'owner focus: priority rank puts the written-first group ahead of the board-first one' ($pr2['C2'] -eq 0 -and $pr2['C1'] -eq 1) "C2=$($pr2['C2']) C1=$($pr2['C1'])"
    Set-Content -LiteralPath $cfgF -Encoding utf8 -Value '{ "focus": { "groups": ["C2", "C1", "C2"] } }'
    Case 'owner focus: a group written twice is listed once' ((@((Get-FocusGroups (J $cr) $cP).groups) -join ',') -eq 'C2,C1') "groups=$((Get-FocusGroups (J $cr) $cP).groups -join ',')"
    Set-Content -LiteralPath $cfgF -Encoding utf8 -Value '{ "focus": { "groups": ["ZZ"] } }'
    $fo3 = Get-FocusGroups (J $cr) $cP
    Case 'owner focus: a list with no open board group in it falls back to the automatic rule and says so' ((@($fo3.groups) -join ',') -eq 'C1' -and $fo3.source.StartsWith('auto (config focus.groups [ZZ] are all closed')) "groups=$($fo3.groups -join ',') src=$($fo3.source)"
    Set-Content -LiteralPath $cfgF -Encoding utf8 -Value '{ "focus": { "groups": [] } }'
    $fo4 = Get-FocusGroups (J $cr) $cP
    Case 'owner focus: an empty list is the automatic rule' ((@($fo4.groups) -join ',') -eq 'C1' -and $fo4.source -eq 'auto') "groups=$($fo4.groups -join ',') src=$($fo4.source)"
    Remove-Item -LiteralPath $cfgF -Force

    # Focus claims (spec 3.1, E1). Close C1: C2 becomes focus and its fix row sorts first.
    $gdoc = J $cr; foreach ($g in $gdoc.groups) { if ($g.id -eq 'C1') { $g.state = 'closed' } }
    foreach ($t in $gdoc.tasks) { $t.claim = $null; if ($t.id -like 'C1.*') { $t.state = 'done' } }
    $gdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $gb1 = & "$S\Claim-Task.ps1" -Repo $cr -Role build -Session build-g1 | ConvertFrom-Json
    Case 'when the earlier group closes the next group is focus and its fix row is first' ($gb1.id -eq 'C2.FIX') $gb1.id
    $gb2 = & "$S\Claim-Task.ps1" -Repo $cr -Role build -Session build-g2 | ConvertFrom-Json
    Case 'then the focus group order' ($gb2.id -eq 'C2.L1') $gb2.id
    # -Task on a non-focus row is refused by name.
    $hdoc = J $cr; foreach ($g in $hdoc.groups) { $g.state = 'released' }; foreach ($t in $hdoc.tasks) { $t.claim = $null; if ($t.id -like 'C1.*') { $t.state = 'ticketed' } }
    $hdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $hr = & "$S\Claim-Task.ps1" -Repo $cr -Role build -Session build-h1 -Task C2.L2
    Case '-Task refuses a row outside the focus set' ($LASTEXITCODE -eq 2 -and ($hr -join ' ') -match 'REFUSED-TASK C2.L2 : not-focus') ($hr -join '|')
    # Cross-group chain: C1.D (ticketed, C1) depends on C2.P (planned, C2). The author tickets C2.P with C1, a builder
    # claims it, and the integrator selector lists it once built (review F4). The other C1 rows are done, so the
    # builder's only focus choice is the root.
    $idoc = J $cr; foreach ($t in $idoc.tasks) { if ($t.id -in @('C1.S1', 'C1.S2', 'C1.P')) { $t.state = 'done' } }
    $idoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $ia = & "$S\Claim-Task.ps1" -Repo $cr -Role author -Session author-i1 | ConvertFrom-Json
    Case 'the author tickets a later-group root the focus group depends on' ($ia.id -eq 'C2.P') $ia.id
    & "$S\Update-Task.ps1" -Repo $cr -Task C2.P -Role author -Session author-i1 -To ticketed -Release -Note 'ticketed' | Out-Null
    $ib = & "$S\Claim-Task.ps1" -Repo $cr -Role build -Session build-i1 | ConvertFrom-Json
    Case 'a builder claims that root with the focus group' ($ib.id -eq 'C2.P') $ib.id
    $jdoc = J $cr; foreach ($t in $jdoc.tasks) { if ($t.id -eq 'C2.P') { $t.state = 'built'; $t.claim = $null } }
    $jdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    . "$S\lib\Inbox.ps1"
    $ic = Get-Claimable (Get-StreamPaths $cr) (J $cr) 'integrate'
    Case 'the integrate selector lists the built root' (@($ic.ids) -contains 'C2.P' -and -not (@($ic.ids) -contains 'C2.L1')) ($ic.ids -join ',')
    # A built row behind a dependency that has not landed is not drainable (Integrate-Patch.ps1 Test-DepsAt), so the
    # integrate gate must not count it (kit item IN-20261126192423-e6e3).
    $wdoc = J $cr; foreach ($t in $wdoc.tasks) { if ($t.id -eq 'C2.P') { $t.dependsOn = @('C1.S1') }; if ($t.id -eq 'C1.S1') { $t.state = 'ticketed' } }
    $wdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $iw = Get-Claimable (Get-StreamPaths $cr) (J $cr) 'integrate'
    Case 'the integrate selector skips a built row whose dependency has not landed' (-not (@($iw.ids) -contains 'C2.P') -and (@($iw.waiting | ForEach-Object { $_.id }) -contains 'C2.P')) ("deps=$(@((J $cr).tasks | Where-Object { $_.id -eq 'C2.P' } | ForEach-Object { $_.dependsOn }) -join ',') s1=$(@((J $cr).tasks | Where-Object { $_.id -eq 'C1.S1' } | ForEach-Object { $_.state }) -join ',') ids=$($iw.ids -join ',') waiting=$(@($iw.waiting | ForEach-Object { $_.id }) -join ',')")
    $jdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $ic2 = Get-Claimable (Get-StreamPaths $cr) (J $cr) 'integrate'
    Case 'the integrate selector lists it again once the board is restored' (@($ic2.ids) -contains 'C2.P') ($ic2.ids -join ',')
    # The integrate gate's own-lock rule (kit item IN-20261126192557-d77d): a beat the last unit wrote is no run in flight.
    $nowU = (Get-Date).ToUniversalTime()
    $lr1 = Get-IntegratorLockRun $nowU.AddMinutes(-3) $nowU.AddMinutes(-1)
    $lr2 = Get-IntegratorLockRun $nowU.AddSeconds(-20) $nowU.AddMinutes(-2)
    $lr3 = Get-IntegratorLockRun $nowU.AddMinutes(-3) $null
    $lr4 = Get-IntegratorLockRun $nowU.AddMinutes(-25) $null
    Case 'integrate lock rule: a beat from before the last unit ended is stale, a later beat is a run, the first unit keeps the beat rule, a 20-min beat is nothing' ($lr1 -eq 'stale-beat' -and $lr2 -eq 'run' -and $lr3 -eq 'run' -and $null -eq $lr4) "$lr1|$lr2|$lr3|$lr4"

    # Gate, inbox and integrator read the same selector (E1). Board: C1 released and focus (its rows planned, C1.D done
    # so no C2 row is in the effective set), C2 released and frozen with every row ticketed.
    $kdoc = J $cr; foreach ($g in $kdoc.groups) { $g.state = 'released' }
    foreach ($t in $kdoc.tasks) { $t.claim = $null; $t.state = if ($t.id -eq 'C1.D') { 'done' } elseif ($t.id -like 'C1.*') { 'planned' } else { 'ticketed' } }
    $kdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $gate = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role build -DryRun)
    Case 'the build gate reads IDLE while only frozen-group rows are ticketed' (($gate -join "`n") -match '(?m)^IDLE nothing to take for build') ($gate -join '|')
    $gateA = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role author -DryRun)
    Case 'the author gate reads GATE planned for the focus group' (($gateA -join "`n") -match '(?m)^GATE planned 3 \(C1\.\S+\) focus C1') ($gateA -join '|')
    # A perf leg's hold (kit item IN-20261115023632-9007): a live hold stops a work runner before its pre-stage claims;
    # a hold whose pid is gone, or whose until has passed, is void and the gate reads as before.
    $phf = Join-Path $cr '.streams\runners\perf-hold.json'; New-Item -ItemType Directory -Path (Split-Path $phf) -Force | Out-Null
    $phNow = (Get-Date).ToUniversalTime()
    @{ pid = $PID; until = $phNow.AddSeconds(600).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'suite-test'; leg = 'Playwright.Perf' } | ConvertTo-Json | Set-Content $phf -Encoding utf8
    $phOut = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role author -DryRun)
    Case 'a live perf hold stops the author runner before its pre-stage' ((($phOut -join "`n") -match '(?m)^PERF-HOLD Playwright\.Perf by suite-test') -and -not (($phOut -join "`n") -match '(?m)^(PRESTAGE|RUN) ')) ($phOut -join '|')
    @{ pid = 999999; until = $phNow.AddSeconds(600).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'suite-test'; leg = 'Playwright.Perf' } | ConvertTo-Json | Set-Content $phf -Encoding utf8
    $phDead = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role author -DryRun)
    @{ pid = $PID; until = $phNow.AddSeconds(-5).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'suite-test'; leg = 'Playwright.Perf' } | ConvertTo-Json | Set-Content $phf -Encoding utf8
    $phOld = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role author -DryRun)
    Remove-Item -LiteralPath $phf -Force
    Case 'a perf hold with a dead pid or a past until is void' ((($phDead -join "`n") -notmatch '(?m)^PERF-HOLD') -and (($phDead -join "`n") -match '(?m)^PRESTAGE ') -and (($phOld -join "`n") -notmatch '(?m)^PERF-HOLD') -and (($phOld -join "`n") -match '(?m)^PRESTAGE ')) "dead=$($phDead -join '|') old=$($phOld -join '|')"
    # The GATE line names the row the claim takes (kit item IN-20261024221545-7b45): claim order, not board order. Both
    # board orders are probed, the last planned row marked an integration fix (claimed first, listed last).
    $gateMiss = @()
    foreach ($rev in @($false, $true)) {
        $gdoc = J $cr; $gl = @($gdoc.tasks); if ($rev) { [array]::Reverse($gl) }; $gdoc.tasks = $gl; $glast = @($gl | Where-Object { $_.state -eq 'planned' })[-1]; $glast['origin'] = 'integration'
        $gdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
        $gOut = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role author -DryRun)
        $gateRow = if (($gOut -join "`n") -match '(?m)^GATE planned \d+ \((\S+)\)') { $Matches[1] } else { '' }
        $gateClaim = (& "$S\Claim-Task.ps1" -Repo $cr -Role author -Session gate-order-probe | Out-String | ConvertFrom-Json).id
        if (-not $gateRow -or $gateRow -ne $gateClaim) { $gateMiss += "reversed=$rev gate=$gateRow claim=$gateClaim" }
        $kdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    }
    Case 'the author GATE line names the row Claim-Task takes' ($gateMiss.Count -eq 0) ($gateMiss -join '; ')
    $snd = & "$S\Send-InboxItem.ps1" -Repo $cr -To stream-build -From owner -Kind request -Ask 'rebuild' -Task C2.L1
    Case 'an inbox item to a builder about a frozen-group row is refused' ($LASTEXITCODE -eq 9 -and ($snd -join ' ') -match 'outside the focus group C1') ($snd -join '|')
    $snd2 = & "$S\Send-InboxItem.ps1" -Repo $cr -To stream-build -From owner -Kind request -Ask 'rebuild' -Task C2.L1 -Force
    Case '-Force files it anyway' ($LASTEXITCODE -eq 0 -and ($snd2 -join ' ') -match '^SENT') ($snd2 -join '|')
    # Review M9: an open item about a frozen row (filed with -Force, or before the focus rule) launches no paid unit.
    $gate2 = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role build -DryRun)
    Case 'the build gate ignores an open inbox item about a frozen-group row' (($gate2 -join "`n") -match '(?m)^IDLE nothing to take for build') ($gate2 -join '|')
    # An owner hold (config focus.frozen) outranks focus.groups at the gate too: C2 in both lists puts C2.L1 in the
    # focus set, yet Claim-Task refuses it 'frozen', so its open item must launch no paid unit (kit item
    # IN-20261212024924-1406).
    $gfCfg = Join-Path $cr '.streams\config.json'; $gfCfgOld = if (Test-Path $gfCfg) { Get-Content $gfCfg -Raw } else { $null }
    '{ "focus": { "groups": ["C1", "C2"], "frozen": ["C2"] } }' | Set-Content $gfCfg -Encoding utf8
    $gate2f = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role build -DryRun)
    if ($null -ne $gfCfgOld) { Set-Content $gfCfg $gfCfgOld -NoNewline -Encoding utf8 } else { Remove-Item $gfCfg -Force }
    Case 'the build gate ignores an open item about a frozen row even when focus.groups lists its group' (($gate2f -join "`n") -match '(?m)^IDLE nothing to take for build') ($gate2f -join '|')
    # An item about a focus row another builder holds live has no taker: a new unit cannot work the row, so the gate
    # waits until that claim ends.
    $hdoc3 = J $cr; foreach ($t in $hdoc3.tasks) { if ($t.id -eq 'C1.S1') { $t.state = 'ticketed' } }
    $hdoc3 | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    [void](& "$S\Claim-Task.ps1" -Repo $cr -Role build -Session other-builder -Task C1.S1)
    $sndH = @(& "$S\Send-InboxItem.ps1" -Repo $cr -To stream-build -From owner -Kind request -Ask 'about the held row' -Task C1.S1)
    $gateH = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role build -DryRun)
    Case 'the build gate ignores an inbox item about a row another session claims live' ((T $cr 'C1.S1').claim.session -eq 'other-builder' -and ($sndH -join ' ') -match '^SENT' -and ($gateH -join "`n") -match '(?m)^IDLE nothing to take for build') "claim=$((T $cr 'C1.S1').claim.session) send=$($sndH -join ' ') gate=$($gateH -join '|')"
    $hdoc4 = J $cr; foreach ($t in $hdoc4.tasks) { if ($t.id -eq 'C1.S1') { $t.claim.beat = (Get-Date).ToUniversalTime().AddHours(-12).ToString('o') } }
    $hdoc4 | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $gateH2 = @(& "$S\Start-StreamRunner.ps1" -Repo $cr -Role build -DryRun)
    Case 'once that claim is stale the item gates a build launch' (($gateH2 -join "`n") -match '(?m)^GATE inbox 1 actionable') ($gateH2 -join '|')
    $hid = if (($sndH -join ' ') -match '(IN-\S+)') { $Matches[1] } else { '' }
    if ($hid) { [void](& "$S\Set-InboxItem.ps1" -Repo $cr -Skill stream-build -Id $hid -Status taken -By held-probe); [void](& "$S\Set-InboxItem.ps1" -Repo $cr -Skill stream-build -Id $hid -Status done -By held-probe) }
    $kdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $ldoc = J $cr; foreach ($t in $ldoc.tasks) { if ($t.id -eq 'C2.L1') { $t.state = 'built'; $t.artifacts.patch = '.streams\patches\C2.L1.patch'; $t.artifacts.check = '.streams\checks\C2.L1.ps1' } }
    $ldoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    & "$S\Enter-Integrator.ps1" -Repo $cr -Session integ-focus | Out-Null
    $ip = @(& "$S\Integrate-Patch.ps1" -Repo $cr -Session integ-focus -NoCommit)
    Case 'the integrator leaves a built frozen-group row alone' (($ip -join ' ') -match 'NOT-FOCUS C2.L1' -and ($ip -join ' ') -match 'NONE' -and (T $cr 'C2.L1').state -eq 'built') ($ip -join '|')
    # An owner hold (config focus.frozen) outranks focus.groups at the integrator too (kit item IN-20261212030036-ae11:
    # G45.T045 landed while G45 sat in both lists, because the drain filtered by the focus set alone).
    $ipCfg = Join-Path $cr '.streams\config.json'; $ipCfgOld = if (Test-Path $ipCfg) { Get-Content $ipCfg -Raw } else { $null }
    '{ "focus": { "groups": ["C1", "C2"], "frozen": ["C2"] } }' | Set-Content $ipCfg -Encoding utf8
    $ipf = @(& "$S\Integrate-Patch.ps1" -Repo $cr -Session integ-focus -NoCommit)
    Case 'the integrator leaves a built row of a frozen group alone even when focus.groups lists it' (($ipf -join ' ') -match 'FROZEN C2\.L1' -and ($ipf -join ' ') -notmatch 'NOT-FOCUS C2\.L1' -and ($ipf -join ' ') -match 'NONE' -and (T $cr 'C2.L1').state -eq 'built') ($ipf -join '|')
    if ($null -ne $ipCfgOld) { Set-Content $ipCfg $ipCfgOld -NoNewline -Encoding utf8 } else { Remove-Item $ipCfg -Force }
    # The status model and page name the focus group (spec 3.1, review F13).
    $fpg = Join-Path $Scratch 'focus-status.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $cr -Session status-focus -Out $fpg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $fph = Get-Content -Raw $fpg
    Case 'the claimable tile names the focus group' ($fph -match 'claimable &middot; of \d+ ticketed[^<]*focus C1') (([regex]::Match($fph, '.{0,60}claimable &middot;.{0,80}')).Value)
    $fj = & "$S\Get-StreamStatus.ps1" -Repo $cr -Json | ConvertFrom-Json
    Case 'the model carries focusGroup and notFocus' ($fj.claimable.focusGroup -eq 'C1' -and [int]$fj.claimable.notFocus -ge 1) ($fj.claimable | ConvertTo-Json -Compress)

    # Focus edges (final review I1-I3). F1 is closed but still holds rows that have not landed: F1.B (blocked) waits on
    # F2.Y, and F1.A (built) is what F2.X waits on. Both F2.Y and F1.A must stay workable or F2 can never close (I1).
    # F2.Z waits on F3.G, a later-group gate, and F2.G is F2's own gate: gates advance with no author claim (I2).
    # F3 holds five ticketed rows; a short buffer with ready F2 work must not read "focus group exhausted" (I3).
    $xr = Join-Path $Scratch 'focusedge'
    New-Item -ItemType Directory -Path $xr -Force | Out-Null
    git -C $xr init -q -b main; git -C $xr config user.email t@t; git -C $xr config user.name t; Grant-GitPolicy $xr
    Set-Content (Join-Path $xr 'x.txt') 'x'; git -C $xr add -A; git -C $xr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $xr | Out-Null
    $xg = { param($id, $g, $st, $deps) $t = CTask $id $g $st 5 $deps ''; $t.kind = 'gate'; $t.writeSet = @(); $t }
    $xdoc = @{
        groups = @(
            @{ id = 'F1'; name = 'closed'; state = 'closed'; origin = 'plan'; scope = @{ include = @('F-1') } }
            @{ id = 'F2'; name = 'focus'; state = 'released'; origin = 'plan'; scope = @{ include = @('F-2') } }
            @{ id = 'F3'; name = 'later'; state = 'released'; origin = 'plan'; scope = @{ include = @('F-3') } })
        tasks = @(
            (CTask 'F1.A' 'F1' 'built' 5 @() ''), (CTask 'F1.B' 'F1' 'blocked' 5 @('F2.Y') ''),
            (CTask 'F2.X' 'F2' 'ticketed' 5 @('F1.A') ''), (CTask 'F2.Y' 'F2' 'ticketed' 5 @() ''),
            (CTask 'F2.P' 'F2' 'planned' 5 @() ''), (CTask 'F2.Z' 'F2' 'planned' 5 @('F3.G') ''),
            (& $xg 'F2.G' 'F2' 'planned' @('F2.X')), (& $xg 'F3.G' 'F3' 'planned' @()),
            (CTask 'F3.T1' 'F3' 'ticketed' 5 @() ''), (CTask 'F3.T2' 'F3' 'ticketed' 5 @() ''), (CTask 'F3.T3' 'F3' 'ticketed' 5 @() ''),
            (CTask 'F3.T4' 'F3' 'ticketed' 5 @() ''), (CTask 'F3.T5' 'F3' 'ticketed' 5 @() ''))
    }
    $xdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $xr '.streams\tasks.json') -Encoding utf8
    $xP = Get-StreamPaths $xr
    $xset = Get-FocusSet (J $xr)
    Case 'focus: a row a closed group''s open row waits on stays in the focus set' ($xset.Contains('F2.Y') -and $xset.Contains('F2.X')) ($xset -join ',')
    Case 'focus: a closed group''s built row a focus row needs is in the focus set' ($xset.Contains('F1.A')) ($xset -join ',')
    $xbc = Get-Claimable $xP (J $xr) 'build'
    Case 'focus: that row is build-claimable' (@($xbc.ids) -contains 'F2.Y') ($xbc.ids -join ',')
    $xic = Get-Claimable $xP (J $xr) 'integrate'
    Case 'focus: the integrator may land the closed group''s built row' (@($xic.ids) -contains 'F1.A') ($xic.ids -join ',')
    # Gates: one status watchdog pass advances every planned gate of the focus set, the later-group one included.
    [void](& "$S\Invoke-Watchdog.ps1" -Repo $xr -Session status-x)
    Case 'focus: the watchdog advances the focus group''s own gate with no author unit' ((T $xr 'F2.G').state -eq 'ticketed') (T $xr 'F2.G').state
    Case 'focus: and a later-group gate a focus row waits on' ((T $xr 'F3.G').state -eq 'ticketed') (T $xr 'F3.G').state
    # DRY reason: two live builders and one live author (idle beats), 2 claimable (F2.X, F2.Y) against a target of 4.
    $now = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    New-Item -ItemType Directory -Path (Join-Path $xr '.streams\idle') -Force | Out-Null
    Set-Content (Join-Path $xr '.streams\idle\build-x1.json') (@{ session = 'build-x1'; role = 'build'; at = $now } | ConvertTo-Json)
    Set-Content (Join-Path $xr '.streams\idle\build-x2.json') (@{ session = 'build-x2'; role = 'build'; at = $now } | ConvertTo-Json)
    Set-Content (Join-Path $xr '.streams\idle\author-x1.json') (@{ session = 'author-x1'; role = 'author'; at = $now } | ConvertTo-Json)
    $xj = & "$S\Get-StreamStatus.ps1" -Repo $xr -Json | ConvertFrom-Json
    $xdry = @($xj.flags | Where-Object { $_ -match 'PIPELINE DRY' })
    Case 'focus: a short buffer with ready focus work does not read "focus group exhausted"' ($xdry.Count -eq 1 -and $xdry[0] -notmatch 'exhausted') ($xdry -join '|')
    $ydoc = J $xr; foreach ($t in $ydoc.tasks) { if ($t.group -eq 'F2' -or $t.id -like 'F1.*') { $t.state = 'integrated'; $t.claim = $null } }
    $ydoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $xr '.streams\tasks.json') -Encoding utf8
    $yj = & "$S\Get-StreamStatus.ps1" -Repo $xr -Json | ConvertFrom-Json
    $ydry = @($yj.flags | Where-Object { $_ -match 'PIPELINE DRY' })
    Case 'focus: with no focus work left it reads "focus group F2 exhausted"' ($ydry.Count -eq 1 -and $ydry[0] -match 'focus group F2 exhausted') ($ydry -join '|')

    # Claimable build work. A builder that claims NONE writes nothing, so on 2026-10-02 the board read "build 0 live"
    # while six builders polled an empty queue (kit item IN-20261002130802-14a3). The board now counts the ticketed rows
    # a build claim would offer and, when that is 0, names the rows the waiting chains bottom out on. K1.C waits on K1.B,
    # which waits on the planned K1.A, so the root is K1.A and K1.B is not named; K1.D waits on an owner gate; K2.X is
    # ticketed and ready but its group is not released.
    $kr = Join-Path $Scratch 'stallrepo'
    New-Item -ItemType Directory -Path $kr -Force | Out-Null
    git -C $kr init -q -b main; git -C $kr config user.email t@t; git -C $kr config user.name t; Grant-GitPolicy $kr
    Set-Content (Join-Path $kr 'x.txt') 'x'; git -C $kr add -A; git -C $kr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $kr | Out-Null
    $kGate = CTask 'K1.G' 'K1' 'ticketed' 5 @() ''; $kGate.kind = 'gate'
    $kdoc = @{
        groups = @(
            @{ id = 'K1'; name = 'stalled'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-K') } }
            @{ id = 'K2'; name = 'unreleased'; state = 'planned'; origin = 'plan'; scope = @{ include = @('FEAT-K2') } })
        tasks = @(
            (CTask 'K1.A' 'K1' 'planned' 5 @() ''),
            (CTask 'K1.B' 'K1' 'ticketed' 5 @('K1.A') ''),
            (CTask 'K1.C' 'K1' 'ticketed' 5 @('K1.B') ''),
            $kGate,
            (CTask 'K1.D' 'K1' 'ticketed' 5 @('K1.G') ''),
            (CTask 'K2.X' 'K2' 'ticketed' 5 @() ''))
    }
    $kdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $kr '.streams\tasks.json') -Encoding utf8
    $kj = & "$S\Get-StreamStatus.ps1" -Repo $kr -Json | ConvertFrom-Json
    $kFlag = @($kj.flags | Where-Object { $_ -match 'claimable 0' })
    Case 'the board counts claimable build rows with the claim''s own gates' ([int]$kj.claimable.count -eq 0 -and [int]$kj.claimable.ticketed -eq 4 -and [int]$kj.claimable.waitingOnDeps -eq 3 -and [int]$kj.claimable.groupNotReleased -eq 0 -and [int]$kj.claimable.notFocus -eq 1) "claimable $($kj.claimable | ConvertTo-Json -Compress)"
    Case 'ticketed with nothing claimable is flagged' ($kFlag.Count -eq 1 -and $kFlag[0] -match '^ticketed 4, claimable 0') ($kj.flags -join ' / ')
    Case 'the flag names the roots the chains bottom out on, not the rows between' ($kFlag.Count -eq 1 -and $kFlag[0] -match 'K1\.A \(needs author\)' -and $kFlag[0] -match 'K1\.G \(owner gate\)' -and $kFlag[0] -notmatch 'K1\.B \(' -and $kFlag[0] -match '1 outside the focus group K1') ([string]$kFlag)
    Case 'a root that blocks more chains is named first' (@($kj.claimable.roots)[0].id -eq 'K1.A' -and [int]@($kj.claimable.roots)[0].blocks -eq 2) (($kj.claimable.roots | ForEach-Object { "$($_.id)=$($_.blocks)" }) -join ',')
    $kst = & "$S\Get-StreamStatus.ps1" -Repo $kr
    Case 'the terminal puts claimable beside the build sessions and stays 6 lines' (@($kst).Count -eq 6 -and [string]$kst[1] -match 'build 0 live \(0 working, 0 idle, 0 claimable of 4 ticketed\)') ([string]$kst[1])
    $kpg = Join-Path $Scratch 'status-stall.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $kr -Session status-k -Out $kpg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    Case 'the page shows the claimable tile, marked when the queue is stalled' ((Get-Content -Raw $kpg) -match '<a class="tile stall" href="#flags"><b>0</b><span>claimable &middot; of 4 ticketed') 'no stalled claimable tile'
    # Land the root: K1.B becomes claimable, the stall flag goes, and the row the board counts is the row a claim takes.
    $kdoc.tasks[0].state = 'built'
    $kdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $kr '.streams\tasks.json') -Encoding utf8
    $kj2 = & "$S\Get-StreamStatus.ps1" -Repo $kr -Json | ConvertFrom-Json
    Case 'a built dependency makes the row claimable and clears the flag' ([int]$kj2.claimable.count -eq 1 -and @($kj2.claimable.ids) -contains 'K1.B' -and -not @($kj2.flags | Where-Object { $_ -match 'claimable 0' }).Count) "claimable $($kj2.claimable | ConvertTo-Json -Compress)"
    $kc = & "$S\Claim-Task.ps1" -Repo $kr -Role build -Session build-k1 | ConvertFrom-Json
    Case 'the row counted claimable is the row a build claim takes' ($kc.id -eq 'K1.B') $kc.id

    # Idle builders. A claim that comes back NONE wrote nothing, so the page read "build 2 live" while the owner ran six
    # builders (kit item IN-20261002150214-6ee3). Now each NONE leaves an idle beat and a claim clears it: two pollers
    # find nothing (K1.C still waits on K1.B), one is working K1.B, and the board reads 3 live, 1 working, 2 idle.
    $ki1 = & "$S\Claim-Task.ps1" -Repo $kr -Role build -Session build-idle1
    $ki2 = & "$S\Claim-Task.ps1" -Repo $kr -Role build -Session build-idle2
    Case 'a NONE claim leaves an idle beat for its session' ([string]$ki1 -eq 'NONE' -and [string]$ki2 -eq 'NONE' -and (Test-Path (Join-Path $kr '.streams\idle\build-idle1.json')) -and -not (Test-Path (Join-Path $kr '.streams\idle\build-k1.json'))) "$ki1 / $ki2 ; idle: $(@(Get-ChildItem (Join-Path $kr '.streams\idle') -ErrorAction SilentlyContinue).Name -join ',')"
    $kj3 = & "$S\Get-StreamStatus.ps1" -Repo $kr -Json | ConvertFrom-Json
    Case 'idle pollers count as live-idle builders' ([int]$kj3.sessions.build.live -eq 3 -and [int]$kj3.sessions.build.working -eq 1 -and [int]$kj3.sessions.build.idle -eq 2) "build $($kj3.sessions.build | ConvertTo-Json -Compress)"
    $kst3 = & "$S\Get-StreamStatus.ps1" -Repo $kr
    Case 'the terminal reads live, working, idle and claimable for build' ([string]$kst3[1] -match 'build 3 live \(1 working, 2 idle, 0 claimable of 3 ticketed\)') ([string]$kst3[1])
    $kpg3 = Join-Path $Scratch 'status-idle.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $kr -Session status-k -Out $kpg3 -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    Case 'the page builders tile shows working and idle' ((Get-Content -Raw $kpg3) -match '<b>3</b><span>builders live &middot; 1 working &middot; 2 idle</span>') 'no working/idle builders tile'
    # An idle beat older than the build limit no longer counts, and a later claim by that session clears its file.
    $oldBeat = (Get-Date).ToUniversalTime().AddMinutes(-90).ToString('yyyy-MM-ddTHH:mm:ssZ')
    Set-Content (Join-Path $kr '.streams\idle\build-idle2.json') (@{ session = 'build-idle2'; role = 'build'; at = $oldBeat } | ConvertTo-Json -Compress)
    $kj4 = & "$S\Get-StreamStatus.ps1" -Repo $kr -Json | ConvertFrom-Json
    Case 'an idle beat past the role limit stops counting' ([int]$kj4.sessions.build.live -eq 2 -and [int]$kj4.sessions.build.idle -eq 1) "build $($kj4.sessions.build | ConvertTo-Json -Compress)"
    $kdoc2 = Get-Content -Raw (Join-Path $kr '.streams\tasks.json') | ConvertFrom-Json -AsHashtable
    ($kdoc2.tasks | Where-Object { $_.id -eq 'K1.B' }).state = 'built'
    $kdoc2 | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $kr '.streams\tasks.json') -Encoding utf8
    $ki5 = & "$S\Claim-Task.ps1" -Repo $kr -Role build -Session build-idle1 | ConvertFrom-Json
    Case 'a claim clears the session''s idle beat' ($ki5.id -eq 'K1.C' -and -not (Test-Path (Join-Path $kr '.streams\idle\build-idle1.json'))) "claimed $($ki5.id)"
    # Quiet builders (kit item IN-20261004152204-9ede). Four builders that had written nothing for 35-45 minutes read as
    # "4 idle" while 43 rows were claimable, so nobody restarted them. A live session with no claim that wrote nothing
    # for over 20 minutes is now quiet, and quiet builders beside claimable rows raise a flag. One that wrote 5 minutes
    # ago is still idle (between tasks).
    $kdoc3 = Get-Content -Raw (Join-Path $kr '.streams\tasks.json') | ConvertFrom-Json -AsHashtable
    $kq = CTask 'K1.E' 'K1' 'ticketed' 5 @() ''
    $kq.history = @(@{ at = (Get-Date).ToUniversalTime().AddMinutes(-60).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'plan-1'; to = 'ticketed'; note = 'fixture' },
        @{ at = (Get-Date).ToUniversalTime().AddMinutes(-30).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'build-gone'; to = 'ticketed'; note = 'released' },
        @{ at = (Get-Date).ToUniversalTime().AddMinutes(-5).ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'build-between'; to = 'ticketed'; note = 'released' })
    $kdoc3.tasks = @($kdoc3.tasks) + @($kq)
    $kdoc3 | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $kr '.streams\tasks.json') -Encoding utf8
    $kj6 = & "$S\Get-StreamStatus.ps1" -Repo $kr -Json | ConvertFrom-Json
    Case 'a claimless builder silent past 20 min is quiet, one 5 min ago is idle' ([int]$kj6.sessions.build.quiet -eq 1 -and @($kj6.sessions.build.quietIds) -contains 'build-gone' -and @($kj6.sessions.build.quietIds) -notcontains 'build-between') "build $($kj6.sessions.build | ConvertTo-Json -Compress -Depth 5)"
    Case 'quiet builders beside claimable rows raise a flag' (@($kj6.flags | Where-Object { $_ -match '^1 build sessions quiet .* while 1 rows are claimable: build-gone' }).Count -eq 1) ($kj6.flags -join ' / ')
    $kst6 = & "$S\Get-StreamStatus.ps1" -Repo $kr
    Case 'the terminal names quiet builders' (@($kst6).Count -eq 6 -and [string]$kst6[1] -match 'idle, 1 quiet, 1 claimable of') ([string]$kst6[1])
    $kpg6 = Join-Path $Scratch 'status-quiet.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $kr -Session status-k -Out $kpg6 -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    Case 'the page builders tile shows quiet' ((Get-Content -Raw $kpg6) -match 'builders live &middot; \d+ working &middot; \d+ idle &middot; 1 quiet</span>') 'no quiet on the builders tile'

    # Suite snapshots. G2 suites run 4 held main-grader.lock from its build to the end of its browser legs, so every
    # author RED re-run queued behind it for hours (kit item IN-20261002150859-0d59). A step-B run now tests a snapshot
    # of main, and the lock is held only while the snapshot is read.
    $sr = Join-Path $Scratch 'suiterepo'
    New-Item -ItemType Directory -Path $sr -Force | Out-Null
    git -C $sr init -q -b main; git -C $sr config user.email t@t; git -C $sr config user.name t; Grant-GitPolicy $sr
    Set-Content (Join-Path $sr 'a.txt') 'base'; Set-Content (Join-Path $sr '.gitignore') '.env'
    git -C $sr add -A; git -C $sr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $sr | Out-Null
    Set-Content (Join-Path $sr 'a.txt') 'dirty'; Set-Content (Join-Path $sr 'new.txt') 'untracked'; Set-Content (Join-Path $sr '.env') 'SECRET=1'
    $srHead = (git -C $sr rev-parse HEAD)
    $srLock = Join-Path $sr '.streams\main-grader.lock'
    $env:STREAM_MAIN_LOCK_WAIT_SECONDS = '1'
    $hold = [IO.FileStream]::new($srLock, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read, 4096, [IO.FileOptions]::DeleteOnClose)
    $o0 = @(& "$S\New-SuiteSnapshot.ps1" -Repo $sr -Session integ-s -Group S1 -Run 1); $x0 = $LASTEXITCODE
    $hold.Dispose()
    Remove-Item Env:\STREAM_MAIN_LOCK_WAIT_SECONDS -ErrorAction SilentlyContinue
    Case 'a snapshot waits for the main-grader lock and creates nothing when it stays busy' ($x0 -eq 5 -and ($o0 -join ' ') -match 'MAIN-GRADER-BUSY' -and -not @(Get-ChildItem (Join-Path $sr '.streams\suites') -ErrorAction SilentlyContinue).Count) "exit $x0 : $($o0 -join ' | ')"
    & "$S\Enter-Integrator.ps1" -Repo $sr -Session integ-s | Out-Null
    # An author's atomic-write temp vanished mid-copy and Copy-Item -Recurse failed the G4 Tier 3 retest (kit item
    # IN-20261010211022-8ba5): a writer's temp is not copied, and a file gone before its copy is skipped.
    $srTk = Join-Path $sr '.streams\tickets'; New-Item -ItemType Directory -Path (Join-Path $srTk 'sub') -Force | Out-Null
    Set-Content (Join-Path $srTk 'T1.md') 'ticket'; Set-Content (Join-Path $srTk 'T1.md.tmp.23472.aceb1561309b') 'half'
    Set-Content (Join-Path $srTk 'sub\T2.md') 'nested'
    . "$S\lib\Streams.ps1"
    $ctSkip = [Collections.Generic.List[string]]::new(); $ctDst = Join-Path $Scratch 'tolerant-copy'; $ctErr = ''
    try { Copy-FilesTolerant $srTk $ctDst @((Join-Path $srTk 'T1.md'), (Join-Path $srTk 'gone.md'), (Join-Path $srTk 'gonedir\x.md')) $ctSkip } catch { $ctErr = "$_" }
    Case 'a file that vanished before its copy is skipped, not thrown' (-not $ctErr -and (Test-Path (Join-Path $ctDst 'T1.md')) -and ($ctSkip -join ',') -eq 'gone.md,gonedir\x.md') "err '$ctErr' skipped '$($ctSkip -join ',')'"
    $o1 = @(& "$S\New-SuiteSnapshot.ps1" -Repo $sr -Session integ-s -Group S1 -Run 1 -CopyIgnored '.env' -Log '.streams\logs\S1.suites.1.txt'); $x1 = $LASTEXITCODE
    $snap1 = [string]$o1[-1]
    Case 'the snapshot is main HEAD plus its dirty diff, untracked files and the named ignored file' ($x1 -eq 0 -and (git -C $snap1 rev-parse HEAD) -eq $srHead -and (Get-Content (Join-Path $snap1 'a.txt')) -eq 'dirty' -and (Test-Path (Join-Path $snap1 'new.txt')) -and (Get-Content (Join-Path $snap1 '.env')) -eq 'SECRET=1') "exit $x1 : $($o1 -join ' | ')"
    $snTk = Join-Path $snap1 '.streams\tickets'
    Case 'the snapshot copies .streams inputs, nested too, but never a writer temp file' ((Test-Path (Join-Path $snTk 'T1.md')) -and (Test-Path (Join-Path $snTk 'sub\T2.md')) -and -not (Test-Path (Join-Path $snTk 'T1.md.tmp.23472.aceb1561309b'))) (@(Get-ChildItem $snTk -Recurse -Name -ErrorAction SilentlyContinue) -join ', ')
    Case 'the suite log records the snapshot HEAD sha' ((Get-Content -Raw (Join-Path $sr '.streams\logs\S1.suites.1.txt')) -match "SNAPSHOT .+ HEAD $srHead dirty \d+") (Get-Content -Raw (Join-Path $sr '.streams\logs\S1.suites.1.txt'))
    $free = $null; try { $free = [IO.FileStream]::new($srLock, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read, 4096, [IO.FileOptions]::DeleteOnClose) } catch { }
    Case 'the main-grader lock is free as soon as the snapshot exists' ($null -ne $free) 'lock still held after the snapshot'
    if ($free) { $free.Dispose() }
    Set-Content (Join-Path $sr 'a.txt') 'main moved on'
    Case 'a write to main after the snapshot does not reach the snapshot' ((Get-Content (Join-Path $snap1 'a.txt')) -eq 'dirty') (Get-Content (Join-Path $snap1 'a.txt'))
    [void](& "$S\Invoke-IntegratorRun.ps1" -Repo $sr -Session integ-s -Log '.streams\logs\S1.cwd.txt' -Command '(Get-Location).Path' -WorkDir $snap1)
    Case 'Invoke-IntegratorRun -WorkDir runs the command in the snapshot' ((Get-Content -Raw (Join-Path $sr '.streams\logs\S1.cwd.txt')) -match [regex]::Escape($snap1)) (Get-Content -Raw (Join-Path $sr '.streams\logs\S1.cwd.txt'))
    [void](& "$S\Invoke-Watchdog.ps1" -Repo $sr -Session status-s)
    Case 'the watchdog keeps the newest snapshot while its session holds a live integrator lock' (Test-Path $snap1) 'snapshot reaped under a live lock'
    $o2 = @(& "$S\New-SuiteSnapshot.ps1" -Repo $sr -Session integ-s -Group S1 -Run 2); $snap2 = [string]$o2[-1]
    # A Tier 2 run still running in the older snapshot keeps it: a Tier 3 snapshot taken meanwhile must not get it reaped.
    $srRuns = Join-Path $sr '.streams\suites\runs'; New-Item -ItemType Directory -Path $srRuns -Force | Out-Null
    $srRec = Join-Path $srRuns 'run-S1-1.json'
    @{ id = 'run-S1-1'; tier = '2'; group = 'S1'; startedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); status = 'running'; snapshot = $snap1; pid = $PID
       pidStart = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o') } | ConvertTo-Json | Set-Content $srRec
    $wdr = @(& "$S\Invoke-Watchdog.ps1" -Repo $sr -Session status-s)
    Case 'the watchdog keeps a snapshot that a running suite run names, even when superseded' ((Test-Path $snap1) -and (Test-Path $snap2)) ($wdr -join ' | ')
    # Legs ended 'done' but the run's process still exports, screens and attributes in the snapshot (kit item
    # IN-20261116152111-6c9e: run-G17-27's snapshot was reaped under its attribution).
    $sx = Get-Content -Raw $srRec | ConvertFrom-Json -AsHashtable; $sx.status = 'done'; $sx.screen = 'pending'; $sx | ConvertTo-Json | Set-Content $srRec
    $wdp = @(& "$S\Invoke-Watchdog.ps1" -Repo $sr -Session status-s)
    Case 'the watchdog keeps a done run''s snapshot while its process still lives (attribution reads it)' ((Test-Path $snap1) -and (Test-Path $snap2)) ($wdp -join ' | ')
    $sx = Get-Content -Raw $srRec | ConvertFrom-Json -AsHashtable; $sx.pid = 999999; $sx.screen = 'done'; $sx | ConvertTo-Json | Set-Content $srRec
    $wds = @(& "$S\Invoke-Watchdog.ps1" -Repo $sr -Session status-s)
    Case 'a superseded snapshot is reaped and the newest kept' (-not (Test-Path $snap1) -and (Test-Path $snap2)) ($wds -join ' | ')
    Remove-Item (Join-Path $sr '.streams\integrator.lock') -Force
    $wde = @(& "$S\Invoke-Watchdog.ps1" -Repo $sr -Session status-s)
    Case 'with no live integrator lock the newest snapshot is reaped too' (-not (Test-Path $snap2)) ($wde -join ' | ')

    # Effective group rank. Group-first author order ticketed a later-group root AFTER the earlier group it holds: on
    # 2026-10-02 G3.T210 sat ticketed for a day on G5.T061, still planned (kit item IN-20261002153754-be85). E1.A
    # depends on E2.M, which depends on E3.R, so both inherit E1 and Chain puts the root first; E2.X and E3.Z are
    # unrelated and keep their own groups. The build sort keeps the row's own group: E3.Q, which E1.C waits on, does
    # not jump E2.B.
    $er = Join-Path $Scratch 'rankrepo'
    New-Item -ItemType Directory -Path $er -Force | Out-Null
    git -C $er init -q -b main; git -C $er config user.email t@t; git -C $er config user.name t; Grant-GitPolicy $er
    Set-Content (Join-Path $er 'x.txt') 'x'; git -C $er add -A; git -C $er commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $er | Out-Null
    $edoc = @{
        groups = @(
            @{ id = 'E1'; name = 'first'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-E1') } }
            @{ id = 'E2'; name = 'second'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-E2') } }
            @{ id = 'E3'; name = 'third'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-E3') } })
        tasks = @(
            (CTask 'E1.A' 'E1' 'planned' 5 @('E2.M') ''),
            (CTask 'E1.B' 'E1' 'planned' 1 @() ''),
            (CTask 'E2.M' 'E2' 'planned' 5 @('E3.R') ''),
            (CTask 'E2.X' 'E2' 'planned' 50 @() ''),
            (CTask 'E3.R' 'E3' 'planned' 5 @() ''),
            (CTask 'E3.Z' 'E3' 'planned' 99 @() ''),
            (CTask 'E1.C' 'E1' 'planned' 5 @('E3.Q') ''),
            (CTask 'E2.B' 'E2' 'ticketed' 5 @() ''),
            (CTask 'E3.Q' 'E3' 'ticketed' 5 @() ''))
    }
    $edoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $er '.streams\tasks.json') -Encoding utf8
    $ea1 = & "$S\Claim-Task.ps1" -Repo $er -Role author -Session author-e1 | ConvertFrom-Json
    Case 'a later-group root that blocks earlier-group work is authored with that earlier group' ($ea1.id -eq 'E3.R') $ea1.id
    # Ready-first is the permanent author key after the effective group (kit item IN-20261002161525-69c9): E1.B, whose
    # ticket a builder could take at once, comes before E2.M, E1.A and E1.C, which all wait on unbuilt rows; the chain
    # then orders those three, the inherited root E2.M first.
    $ea2 = & "$S\Claim-Task.ps1" -Repo $er -Role author -Session author-e2 | ConvertFrom-Json
    Case 'a ready row beats a not-ready row inside its effective group' ($ea2.id -eq 'E1.B') $ea2.id
    $ea3 = & "$S\Claim-Task.ps1" -Repo $er -Role author -Session author-e3 | ConvertFrom-Json
    $ea4 = & "$S\Claim-Task.ps1" -Repo $er -Role author -Session author-e4 | ConvertFrom-Json
    $ea5 = & "$S\Claim-Task.ps1" -Repo $er -Role author -Session author-e5 | ConvertFrom-Json
    $ea6 = & "$S\Claim-Task.ps1" -Repo $er -Role author -Session author-e6
    Case 'the inherited rank is transitive and the chain puts the root ahead of its dependents' ((@($ea3.id, $ea4.id, $ea5.id) -join ',') -eq 'E2.M,E1.A,E1.C') "$($ea3.id),$($ea4.id),$($ea5.id)"
    # AUTHOR SPILL (owner ruling 2026-10-12): with nothing left for authors in the focus set, the author queue spills into
    # the next released group: E2.X (group E2) before E3.Z (E3). Builders never spill (next case).
    $ea6j = if ("$ea6" -ne 'NONE') { ($ea6 -join "`n") | ConvertFrom-Json } else { [pscustomobject]@{ id = 'NONE' } }
    Case 'with the focus set exhausted for authors, the next group''s row is an author spill' ($ea6j.id -eq 'E2.X') "$($ea6j.id) (E2.X is outside E1's effective set)"
    $eb1 = & "$S\Claim-Task.ps1" -Repo $er -Role build -Session build-e1 | ConvertFrom-Json
    Case 'the build sort offers only the effective set: E2.B waits, E3.Q (holds E1.C) is taken (focus)' ($eb1.id -eq 'E3.Q') $eb1.id
    $edoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $er '.streams\tasks.json') -Encoding utf8
    $ej = & "$S\Get-StreamStatus.ps1" -Repo $er -Json | ConvertFrom-Json
    $eR = @($ej.authorRank | Where-Object { $_.id -eq 'E3.R' })
    Case 'the page model names the inherited group and the row it comes through' ($eR.Count -eq 1 -and $eR[0].effectiveGroup -eq 'E1' -and $eR[0].via -eq 'E1.A' -and -not @($ej.authorRank | Where-Object { $_.id -in @('E3.Z', 'E2.X', 'E1.A') }).Count) (($ej.authorRank | ConvertTo-Json -Compress))
    # FROZEN GROUPS (kit item IN-20261122032828-7a58): an owner hold in config focus.frozen stops every claim of that
    # group: no author spill into it, no focus pull of its rows, no build claim, and Claim-Task -Task refuses it.
    $efr = Join-Path $Scratch 'rankrepo'   # $eR above shares $er's name (names are case-insensitive)
    $edoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $efr '.streams\tasks.json') -Encoding utf8
    $ecfg = Join-Path $efr '.streams\config.json'; $ecfgOld = if (Test-Path $ecfg) { Get-Content $ecfg -Raw } else { $null }
    '{ "focus": { "groups": [], "frozen": ["E2", "e3"] } }' | Set-Content $ecfg -Encoding utf8
    $efz = @(1..4 | ForEach-Object { $o = & "$S\Claim-Task.ps1" -Repo $efr -Role author -Session "author-fz$_"; if ("$o" -eq 'NONE') { 'NONE' } else { (($o -join "`n") | ConvertFrom-Json).id } })
    Case 'a frozen group is never claimed by an author, by focus pull or by spill' ((@($efz | Where-Object { $_ -match '^E[23]\.' }).Count -eq 0) -and $efz[3] -eq 'NONE') ($efz -join ',')
    $efb = & "$S\Claim-Task.ps1" -Repo $efr -Role build -Session build-fz1
    Case 'a frozen group''s ticketed row is never claimed by a builder' ("$efb" -eq 'NONE') "$efb"
    $eft = & "$S\Claim-Task.ps1" -Repo $efr -Role author -Session author-fz9 -Task E2.X 2>&1; $eftCode = $LASTEXITCODE
    Case 'Claim-Task -Task refuses a row of a frozen group' ($eftCode -eq 2 -and "$eft" -match 'REFUSED-TASK E2\.X : frozen') "$eftCode $eft"
    # WRITE-SET CLASH AT BUILD CLAIM (plan change B6, kit item IN-20261212013338-73d7): a write set revised after planning
    # can overlap a row now building; the build sort skips such a ticketed row and -Task refuses it, naming the row.
    $wcr = Join-Path $Scratch 'clashrepo'
    New-Item -ItemType Directory -Path $wcr -Force | Out-Null
    git -C $wcr init -q -b main; git -C $wcr config user.email t@t; git -C $wcr config user.name t; Grant-GitPolicy $wcr
    Set-Content (Join-Path $wcr 'x.txt') 'x'; git -C $wcr add -A; git -C $wcr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $wcr | Out-Null
    $wcA = CTask 'W1.A' 'W1' 'ticketed' 5 @() ''; $wcA.writeSet = @('shared.txt', 'W1.A.txt')
    $wcB = CTask 'W1.B' 'W1' 'building' 5 @() ''; $wcB.writeSet = @('shared.txt')
    $wcB.claim = @{ session = 'build-wc0'; role = 'build'; at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); beat = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
    $wcC = CTask 'W1.C' 'W1' 'ticketed' 9 @() ''
    @{ groups = @(@{ id = 'W1'; name = 'clash'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-W1') } }); tasks = @($wcA, $wcB, $wcC) } |
        ConvertTo-Json -Depth 20 | Set-Content (Join-Path $wcr '.streams\tasks.json') -Encoding utf8
    $wc1 = & "$S\Claim-Task.ps1" -Repo $wcr -Role build -Session build-wc1
    $wc1id = if ("$wc1" -eq 'NONE') { 'NONE' } else { (($wc1 -join "`n") | ConvertFrom-Json).id }
    $wc2 = & "$S\Claim-Task.ps1" -Repo $wcr -Role build -Session build-wc2
    Case 'the build sort skips a ticketed row whose write set a building row writes' ($wc1id -eq 'W1.C' -and "$wc2" -eq 'NONE') "$wc1id / $wc2"
    $wct = & "$S\Claim-Task.ps1" -Repo $wcr -Role build -Session build-wc3 -Task W1.A 2>&1; $wctCode = $LASTEXITCODE
    Case 'Claim-Task -Task refuses a write-set clash with a building row and names it' ($wctCode -eq 2 -and "$wct" -match 'REFUSED-TASK W1\.A : write-set-clash, row\(s\) W1\.B now building') "$wctCode $wct"
    # A fix on a frozen row's file never JOINS it (kit item IN-20261122115223-b907): nobody claims that row, so the fix
    # would never land. The fix is its own row and the frozen row is ordered after it; a focus row still takes the join.
    # A fix joins only a row a builder can take now (kit item IN-20261125002755-7710): E1.B is made a claimable ticketed
    # row, and E1.A, which waits on an unbuilt row, must not take the join.
    $efj = J $efr; foreach ($row in @($efj.tasks)) { if ($row.id -eq 'E1.B') { $row.state = 'ticketed'; $row.claim = $null } }
    $efj | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $efr '.streams\tasks.json') -Encoding utf8
    $efx = Join-Path $Scratch 'fix-frozen.json'
    @{ tasks = @(@{ id = 'E1.F9'; group = 'E1'; title = 'fix on frozen file'; why = @('AC-9'); kind = 'code'; writeSet = @('E2.X.txt'); estMinutes = 10 }
                 @{ id = 'E1.F8'; group = 'E1'; title = 'fix on focus file'; why = @('AC-8'); kind = 'code'; writeSet = @('E1.B.txt'); estMinutes = 10 }
                 @{ id = 'E1.F6'; group = 'E1'; title = 'fix on waiting file'; why = @('AC-6'); kind = 'code'; writeSet = @('E1.A.txt'); estMinutes = 10 }) } | ConvertTo-Json -Depth 10 | Set-Content $efx
    $efxo = & "$S\Add-Tasks.ps1" -Repo $efr -Role integrate -Session integ-fz -File $efx 2>&1; $efxCode = $LASTEXITCODE
    $efxX = T $efr 'E2.X'
    Case 'a fix on a frozen row''s file is its own row and the frozen row waits on it' (
        $efxCode -eq 0 -and "$efxo" -match 'PARKED-AFTER E2\.X after E1\.F9' -and "$efxo" -notmatch 'JOINED E1\.F9' -and (T $efr 'E1.F9').state -eq 'planned' -and
        @($efxX.dependsOn) -contains 'E1.F9' -and "$($efxX.dependsWhy.'E1.F9')" -match 'not worked now') "$efxCode $efxo"
    Case 'a fix on a focus row''s file still joins it' ("$efxo" -match 'JOINED E1\.F8 into E1\.B' -and -not ((J $efr).tasks | Where-Object { $_.id -eq 'E1.F8' })) "$efxo"
    Case 'a fix on a row that is not claimable now is its own row and that row waits on it' (
        "$efxo" -notmatch 'JOINED E1\.F6' -and "$efxo" -match 'ORDERED-AFTER E1\.A after E1\.F6' -and (T $efr 'E1.F6').state -eq 'planned' -and
        @((T $efr 'E1.A').dependsOn) -contains 'E1.F6' -and "$((T $efr 'E1.A').dependsWhy.'E1.F6')" -match 'not claimable now') "$efxo"
    # A fix on a frozen row's file AND a focus row's file (kit item IN-20261125002755-7710) never joins: it stays its
    # own row, both rows wait on it, and no row is left depending on a fix that never became a row.
    $efy = Join-Path $Scratch 'fix-frozen2.json'
    @{ tasks = @(@{ id = 'E1.F7'; group = 'E1'; title = 'fix on both'; why = @('AC-7'); kind = 'code'; writeSet = @('E2.X.txt', 'E1.B.txt'); estMinutes = 10 }) } | ConvertTo-Json -Depth 10 | Set-Content $efy
    $efyo = & "$S\Add-Tasks.ps1" -Repo $efr -Role integrate -Session integ-fz -File $efy 2>&1; $efyCode = $LASTEXITCODE
    $efyOrder = & "$S\Test-BoardOrder.ps1" -Repo $efr 2>&1
    Case 'a fix on a frozen and a focus row''s file is its own row and both wait on it' (
        $efyCode -eq 0 -and "$efyo" -notmatch 'JOINED E1\.F7' -and (T $efr 'E1.F7').state -eq 'planned' -and
        @((T $efr 'E2.X').dependsOn) -contains 'E1.F7' -and @((T $efr 'E1.B').dependsOn) -contains 'E1.F7' -and "$efyOrder" -notmatch 'UNKNOWN-DEP') "$efyCode $efyo / $efyOrder"
    if ($null -ne $ecfgOld) { Set-Content $ecfg $ecfgOld -NoNewline -Encoding utf8 } else { Remove-Item $ecfg -Force }
    $edoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $efr '.streams\tasks.json') -Encoding utf8

    # Claimable buffer (owner ruling 2026-10-02, kit item IN-20261002160453-9384, amended by IN-20261002161525-69c9).
    # Target = 2 claimable rows per live builder; below it the board raises PIPELINE DRY with the dominant reason, and
    # the page marks the tile and the flag. The AUTHOR sort puts planned rows whose dependencies are all built ahead of
    # longer chains that still wait, after the group key, ALWAYS: with no live builder as well as with one.
    $br = Join-Path $Scratch 'bufrepo'
    New-Item -ItemType Directory -Path $br -Force | Out-Null
    git -C $br init -q -b main; git -C $br config user.email t@t; git -C $br config user.name t; Grant-GitPolicy $br
    Set-Content (Join-Path $br 'x.txt') 'x'; git -C $br add -A; git -C $br commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $br | Out-Null
    $bq = CTask 'B1.Q' 'B1' 'building' 1 @() ''
    $bdoc = @{
        groups = @(
            @{ id = 'B0'; name = 'zero'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-B0') } }
            @{ id = 'B1'; name = 'one'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-B1') } })
        tasks = @(
            (CTask 'B0.U' 'B0' 'planned' 5 @('B1.Q') ''),
            $bq,
            (CTask 'B1.D' 'B1' 'planned' 99 @('B1.Q') ''),
            (CTask 'B1.E' 'B1' 'planned' 3 @() ''),
            (CTask 'B1.W' 'B1' 'ticketed' 5 @('B1.D') ''))
    }
    $bdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $br '.streams\tasks.json') -Encoding utf8
    $bn1 = @(& "$S\Claim-Task.ps1" -Repo $br -Role author -Session author-b1 | ConvertFrom-Json)
    $bn2 = @(& "$S\Claim-Task.ps1" -Repo $br -Role author -Session author-b2)
    Remove-Item (Join-Path $br '.streams\idle\author-b2.json') -ErrorAction SilentlyContinue   # its NONE beat would make an author live
    $bn2j = if ($bn2[-1] -ne 'NONE') { ($bn2 -join "`n") | ConvertFrom-Json } else { [pscustomobject]@{ id = 'NONE' } }
    Case 'no live builder: the focus row is taken first, then the author spills to the ready later-group row' ($bn1[0].id -eq 'B0.U' -and $bn2j.id -eq 'B1.E') "$($bn1[0].id),$($bn2j.id)"
    $bdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $br '.streams\tasks.json') -Encoding utf8
    $bnone = @(& "$S\Claim-Task.ps1" -Repo $br -Role build -Session build-b1)
    $bj0 = & "$S\Get-StreamStatus.ps1" -Repo $br -Json | ConvertFrom-Json
    Case 'one idle builder sets target 2 and the buffer is short' ($bnone[-1] -eq 'NONE' -and $bj0.buffer.liveBuilders -eq 1 -and $bj0.buffer.target -eq 2 -and $bj0.buffer.claimable -eq 0 -and $bj0.buffer.dry) (($bj0.buffer | ConvertTo-Json -Compress) + ' ' + ($bnone -join '|'))
    Case 'PIPELINE DRY names no author live first when planned rows wait on nobody' ([string]$bj0.flags[0] -like 'PIPELINE DRY: claimable 0 of target 2 (2 x 1 live builders) - no author live*') ([string]$bj0.flags[0])
    $bs1 = @(& "$S\Claim-Task.ps1" -Repo $br -Role author -Session author-b3 | ConvertFrom-Json)
    $bs2 = @(& "$S\Claim-Task.ps1" -Repo $br -Role author -Session author-b4)
    $bs2j = if ($bs2[-1] -ne 'NONE') { ($bs2 -join "`n") | ConvertFrom-Json } else { [pscustomobject]@{ id = 'NONE' } }
    Case 'with a builder live the author order is the same (focus, then spill)' ($bs1[0].id -eq 'B0.U' -and $bs2j.id -eq 'B1.E') "$($bs1[0].id),$($bs2j.id)"
    $bj1 = & "$S\Get-StreamStatus.ps1" -Repo $br -Json | ConvertFrom-Json
    Case 'with authors live the reason is the exhausted focus group (focus)' ([string]$bj1.flags[0] -like 'PIPELINE DRY:*focus group B0 exhausted (1 ticketed*' -and $bj1.buffer.waitingOnUnticketed -eq 0) ([string]$bj1.flags[0])
    $bpg = Join-Path $Scratch 'buf-status.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $br -Session status-buf -Out $bpg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $bph = Get-Content -Raw $bpg
    Case 'the page marks the claimable tile and the PIPELINE DRY flag' ($bph -match 'class="tile stall"[^>]*><b>0</b><span>claimable &middot; of 1 ticketed &middot; target 2' -and $bph -match 'class="flag dry">PIPELINE DRY') (([regex]::Match($bph, '.{0,80}claimable &middot;.{0,80}')).Value)
    # An integration fix that is NOT ready still comes before a ready row of an earlier group.
    $bdoc.tasks += (CTask 'B0.F' 'B0' 'planned' 1 @('B1.Q') 'integration')   # inside the focus group (spec 3.1)
    $bdoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $br '.streams\tasks.json') -Encoding utf8
    $bf = @(& "$S\Claim-Task.ps1" -Repo $br -Role author -Session author-b5 | ConvertFrom-Json)
    Case 'an integration fix still comes first, ready or not' ($bf[0].id -eq 'B0.F') $bf[0].id

    # Main tree held and author releases per hour (kit item IN-20261002161450-c89b). On 2026-10-02 G2 suite runs held
    # main-grader.lock about 9 of 15 hours and releases fell to 0-7/h with nothing on the board showing it. L1.R was
    # released 2.5 h ago and L1.S 0.2 h ago; the gate L1.G advanced with no ticket and L1.T arrived ticketed from the
    # plan, so neither counts. The lock is held for real (DeleteOnClose, FileShare.Read, as Enter-MainTreeLock holds it),
    # because a plain read of a held lock fails and printed 'held by: ?'.
    $lr = Join-Path $Scratch 'lockrepo'
    New-Item -ItemType Directory -Path $lr -Force | Out-Null
    git -C $lr init -q -b main; git -C $lr config user.email t@t; git -C $lr config user.name t; Grant-GitPolicy $lr
    Set-Content (Join-Path $lr 'x.txt') 'x'; git -C $lr add -A; git -C $lr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $lr | Out-Null
    $ago = { param([double] $h) (Get-Date).ToUniversalTime().AddHours(-$h).ToString('yyyy-MM-ddTHH:mm:ssZ') }
    $tkR = CTask 'L1.R' 'L1' 'ticketed' 5 @() ''; $tkR.history = @(@{ at = (& $ago 5); by = 'plan-1'; to = 'planned'; note = 'plan' }, @{ at = (& $ago 2.5); by = 'author-1'; to = 'ticketed'; note = 'ticket' })
    $tkS = CTask 'L1.S' 'L1' 'ticketed' 5 @() ''; $tkS.history = @(@{ at = (& $ago 5); by = 'plan-1'; to = 'planned'; note = 'plan' }, @{ at = (& $ago 1); by = 'author-1'; to = 'planned'; note = 'claimed by author' }, @{ at = (& $ago 0.2); by = 'author-1'; to = 'ticketed'; note = 'ticket' })
    $tkG = CTask 'L1.G' 'L1' 'ticketed' 5 @() ''; $tkG.kind = 'gate'; $tkG.history = @(@{ at = (& $ago 5); by = 'plan-1'; to = 'planned'; note = 'plan' }, @{ at = (& $ago 0.1); by = 'author-1'; to = 'ticketed'; note = 'gate: no ticket needed' })
    $tkT = CTask 'L1.T' 'L1' 'ticketed' 5 @() ''
    @{ groups = @(@{ id = 'L1'; name = 'lock'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-L') } }); tasks = @($tkR, $tkS, $tkG, $tkT) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $lr '.streams\tasks.json') -Encoding utf8
    $lLock = Join-Path $lr '.streams\main-grader.lock'
    $holdLock = { param([string] $text) $fs = [IO.FileStream]::new($lLock, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read, 4096, [IO.FileOptions]::DeleteOnClose); $b = [Text.Encoding]::UTF8.GetBytes($text); $fs.Write($b, 0, $b.Length); $fs.Flush(); $fs }
    $lh1 = & $holdLock "suite G2.suites.4 pid 4242 at $(& $ago 0.5)"
    $lj = & "$S\Get-StreamStatus.ps1" -Repo $lr -Json | ConvertFrom-Json
    $lFlag = @($lj.flags | Where-Object { $_ -like 'main tree held*' })
    Case 'a main-grader lock held past 20 minutes is flagged with its holder and age' ($lFlag.Count -eq 1 -and $lFlag[0] -match "^main tree held (29|30|31) min by 'suite G2\.suites\.4 pid 4242 at ") ($lj.flags -join ' / ')
    Case 'releases per hour count only planned-to-ticketed authoring, oldest hour first' ((@($lj.releases.perHour) -join ' ') -eq '0 0 0 1 0 1' -and [int]$lj.releases.total -eq 2) (($lj.releases | ConvertTo-Json -Compress))
    $lpg = Join-Path $Scratch 'lock-status.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $lr -Session status-l -Out $lpg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $lph = Get-Content -Raw $lpg
    Case 'the page shows releases per hour beside the claimable tile and the held flag' ($lph -match 'claimable &middot;[^<]*</span></a>\s*<div class="tile"><b>1</b><span>released last hour &middot; per hour, last 6 h: 0 0 0 1 0 1' -and $lph -match 'main tree held') (([regex]::Match($lph, 'claimable &middot;.{0,200}')).Value)
    $lh1.Dispose(); $lh2 = & $holdLock "integ-1 apply G1.T1 pid 1 at $(& $ago 0.1)"
    $lj2 = & "$S\Get-StreamStatus.ps1" -Repo $lr -Json | ConvertFrom-Json
    $lh2.Dispose()
    $lj3 = & "$S\Get-StreamStatus.ps1" -Repo $lr -Json | ConvertFrom-Json
    Case 'a short hold and a free lock raise no flag' (-not @($lj2.flags | Where-Object { $_ -like 'main tree held*' }).Count -and [int]$lj2.mainLock.minutes -le 7 -and $null -eq $lj3.mainLock) "$($lj2.flags -join ' / ') | $($lj3.mainLock | ConvertTo-Json -Compress)"

    # Builder check plus author grader. The RED moved from the author to the builder's worktree and the builder now
    # records its own check (clause tests plus impact tests); a row's author grader stays as one more check (kit items
    # IN-20261002160453-ce2a, IN-20261002160643-741d). Invoke-Grader runs both into one log and fails when either does.
    $gr = Join-Path $Scratch 'chkrepo'
    New-Item -ItemType Directory -Path $gr -Force | Out-Null
    git -C $gr init -q -b main; git -C $gr config user.email t@t; git -C $gr config user.name t; Grant-GitPolicy $gr
    Set-Content (Join-Path $gr 'x.txt') 'x'; git -C $gr add -A; git -C $gr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $gr | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $gr '.streams\checks') -Force | Out-Null
    Set-Content (Join-Path $gr '.streams\graders\H1.G.ps1') @'
param([string]$Root)
if (Test-Path (Join-Path $Root 'impl.txt')) { 'PASS A1'; exit 0 } else { 'FAIL A1: impl.txt missing'; exit 1 }
'@
    Set-Content (Join-Path $gr '.streams\checks\H1.G.ps1') @'
param([string]$Root)
'PASS I1'
if (Test-Path (Join-Path $Root 'impl.txt')) { 'PASS A2'; exit 0 } else { 'FAIL A2: impl.txt missing'; exit 1 }
'@
    $hT = CTask 'H1.G' 'H1' 'building' 5 @() ''; $hT.artifacts.check = '.streams\checks\H1.G.ps1'
    $hN = CTask 'H1.N' 'H1' 'building' 5 @() ''; $hN.artifacts.grader = $null
    $hO = CTask 'H1.O' 'H1' 'building' 5 @() ''; $hO.artifacts.grader = '.streams\graders\H1.G.ps1'
    @{ groups = @(@{ id = 'H1'; name = 'checks'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-H') } }); tasks = @($hT, $hN, $hO) } |
        ConvertTo-Json -Depth 20 | Set-Content (Join-Path $gr '.streams\tasks.json') -Encoding utf8
    $hwt = Join-Path $Scratch 'chk-wt'; New-Item -ItemType Directory -Path $hwt -Force | Out-Null
    $hr1 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.G -Root $hwt -Only grader -Label red -ExpectRed); $hx1 = $LASTEXITCODE
    $hl1 = Get-Content -Raw (Join-Path $gr '.streams\logs\H1.G.grader.red.txt')
    Case 'builder RED on a fresh tree runs ONLY the author grader' ($hx1 -eq 0 -and $hl1 -match 'FAIL A1' -and $hl1 -notmatch '(?m)^(PASS|FAIL) (A2|I1)\b') "exit $hx1 : $hl1"
    $hr2 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.G -Root $hwt -Only check -Label red-check -ExpectRed); $hx2 = $LASTEXITCODE
    $hl2 = Get-Content -Raw (Join-Path $gr '.streams\logs\H1.G.grader.red-check.txt')
    Case 'the clause-test RED runs only the builder check' ($hx2 -eq 0 -and $hl2 -match 'FAIL A2' -and $hl2 -match 'PASS I1' -and $hl2 -notmatch '(?m)^(PASS|FAIL) A1\b') "exit $hx2 : $hl2"
    $hr3 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.G -Root $hwt -Label wt); $hx3 = $LASTEXITCODE
    $hl3 = Get-Content -Raw (Join-Path $gr '.streams\logs\H1.G.grader.wt.txt')
    Case 'a default run grades check AND grader into one log and fails when either fails' ($hx3 -ne 0 -and $hl3 -match 'FAIL A2' -and $hl3 -match 'FAIL A1' -and $hl3 -match '(?m)^GRADER sha \S+\+\S+ ') "exit $hx3 : $hl3"
    Set-Content (Join-Path $hwt 'impl.txt') 'done'
    # Integrate-Patch and Close-Group call the grader with &: it must leave the caller's STREAM_TASK and since as it found them.
    $envT0 = $env:STREAM_TASK; $envS0 = $env:STREAM_SINCE_UTC; $env:STREAM_TASK = 'outer-task'; $env:STREAM_SINCE_UTC = 'outer-since'
    $hr4 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.G -Root $hwt -Label wt); $hx4 = $LASTEXITCODE
    $envT1 = $env:STREAM_TASK; $envS1 = $env:STREAM_SINCE_UTC; $env:STREAM_TASK = $envT0; $env:STREAM_SINCE_UTC = $envS0
    Case 'a grader run restores the caller''s STREAM_TASK and STREAM_SINCE_UTC' ($envT1 -eq 'outer-task' -and $envS1 -eq 'outer-since') "STREAM_TASK=$envT1 STREAM_SINCE_UTC=$envS1"
    Case 'check and grader both green is a PASS' ($hx4 -eq 0 -and ($hr4 -join ' ') -match 'PASS A1' -and ($hr4 -join ' ') -match 'PASS A2') "exit $hx4 : $($hr4 -join ' | ')"
    # An inherited ENABLED backup privilege lets a deny-ACL test read what it denied itself: the grader disables it.
    $privOk = @(& whoami.exe /priv 2>&1) -match '^SeBackupPrivilege\s'
    if ($privOk) {
        $privOut = Join-Path $Scratch 'grader-priv.txt'
        Set-Content (Join-Path $gr '.streams\graders\H1.V.ps1') @"
param([string]`$Root)
& whoami.exe /priv | Set-Content -Path '$privOut'
'PASS P1'; exit 0
"@
        $hd = J $gr; $hV = CTask 'H1.V' 'H1' 'building' 5 @() ''; $hV.artifacts.grader = '.streams\graders\H1.V.ps1'
        $hd.tasks = @($hd.tasks) + @($hV); $hd | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $gr '.streams\tasks.json') -Encoding utf8
        $privCmd = ". '$S\lib\Streams.ps1'; `$null = Set-StreamTokenPrivilege SeBackupPrivilege `$true; `$null = Set-StreamTokenPrivilege SeRestorePrivilege `$true; " +
            "if (-not ((whoami.exe /priv) -match '^SeBackupPrivilege\s.*\bEnabled')) { 'NOT-ENABLED'; exit 9 }; & '$S\Invoke-Grader.ps1' -Repo '$gr' -Task H1.V -Root '$hwt' -Label priv; exit `$LASTEXITCODE"
        $privRun = @(& pwsh -NoProfile -Command $privCmd 2>&1); $privX = $LASTEXITCODE
        $privSeen = if (Test-Path $privOut) { Get-Content -Raw $privOut } else { '' }
        Case 'a grader started with SeBackupPrivilege/SeRestorePrivilege enabled runs its child with both disabled' ($privX -eq 0 -and
            $privSeen -match '(?m)^SeBackupPrivilege\s.*\bDisabled' -and $privSeen -match '(?m)^SeRestorePrivilege\s.*\bDisabled') "exit $privX : $($privRun -join ' | ') : $privSeen"
    } else { 'SKIP grader privilege case: this token holds no SeBackupPrivilege' }
    $hr5 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.N -Root $hwt -Label wt); $hx5 = $LASTEXITCODE
    Case 'a row with neither a check nor a grader is NO-GRADER' ($hx5 -eq 4 -and ($hr5 -join ' ') -match 'NO-GRADER H1\.N') "exit $hx5 : $($hr5 -join ' | ')"
    $hr6 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.O -Root $hwt -Only check -Label red-check -ExpectRed); $hx6 = $LASTEXITCODE
    Case '-Only check on a row with only an author grader is NO-GRADER' ($hx6 -eq 4) "exit $hx6 : $($hr6 -join ' | ')"
    $hr7 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.O -Root $hwt -Label wt); $hx7 = $LASTEXITCODE
    $hl7 = Get-Content -Raw (Join-Path $gr '.streams\logs\H1.O.grader.wt.txt')
    Case 'a row with only an author grader grades as before, one hash, no section header' ($hx7 -eq 0 -and $hl7 -match '(?m)^GRADER sha [0-9A-Fa-f]+ ' -and $hl7 -notmatch '\+' -and $hl7 -notmatch '(?m)^== ') "exit $hx7 : $hl7"
    # A Python check (.py, root as its one positional argument) runs under python, never pwsh -File, which refuses a
    # non-.ps1 file (kit item IN-20261113183233-fd7f: G26.T447 went red on main with no clause run).
    Set-Content (Join-Path $gr '.streams\checks\H1.P.py') @'
import sys, os
root = sys.argv[1]
ok = os.path.exists(os.path.join(root, "impl.txt"))
print(("PASS" if ok else "FAIL") + " P1" + ("" if ok else ": impl.txt missing"))
sys.exit(0 if ok else 1)
'@
    $pd = J $gr
    $hP = CTask 'H1.P' 'H1' 'building' 5 @() ''; $hP.artifacts.check = '.streams\checks\H1.P.py'; $hP.artifacts.grader = $null
    $pd.tasks = @($pd.tasks) + @($hP)
    $pd | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $gr '.streams\tasks.json') -Encoding utf8
    $hr8 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.P -Root $hwt -Label wt); $hx8 = $LASTEXITCODE
    Case 'a .py check runs under python and its clause lines grade' ($hx8 -eq 0 -and ($hr8 -join ' ') -match 'PASS P1') "exit $hx8 : $($hr8 -join ' | ')"
    $pwt = Join-Path $Scratch 'chk-wt-py'; New-Item -ItemType Directory -Path $pwt -Force | Out-Null
    $hr9 = @(& "$S\Invoke-Grader.ps1" -Repo $gr -Task H1.P -Root $pwt -Label red-check -Only check -ExpectRed -BeatSession 'chk-beat'); $hx9 = $LASTEXITCODE
    $hl9 = Get-Content -Raw (Join-Path $gr '.streams\logs\H1.P.grader.red-check.txt')
    Case 'a .py check under a beating run is a real RED with its clause named' ($hx9 -eq 0 -and $hl9 -match 'FAIL P1' -and $hl9 -notmatch "\.ps1' extension") "exit $hx9 : $hl9"

    # Left to plan (kit items IN-20261009131901-10e4, IN-20261009132301-e0a4): the acceptance clauses of READY requirement
    # files that no row names, over ALL requirements, with a per-group count and a 'not in any group' count. The folder is
    # found from the repo root although tasks.json points elsewhere; a DRAFT template is not a goal; a row names a clause
    # in its why (an array), its tests (a longer token names its prefix) or its ticket. A closed group with a clause no row
    # names makes the count untrustworthy, so it reads unknown with the reason, never a number.
    $pr = Join-Path $Scratch 'planrepo'
    New-Item -ItemType Directory -Path (Join-Path $pr 'docs\requirements\features'), (Join-Path $pr 'docs\requirements\templates') -Force | Out-Null
    git -C $pr init -q -b main; git -C $pr config user.email t@t; git -C $pr config user.name t; Grant-GitPolicy $pr
    Set-Content (Join-Path $pr 'x.txt') 'x'; git -C $pr add -A; git -C $pr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $pr | Out-Null
    Set-Content (Join-Path $pr 'docs\requirements\features\FEAT-A-001.yaml') "id: FEAT-A-001`nstatus: READY`nacceptance:`n- id: AC-A-001`n  given:`n  - a`n- id: AC-A-002`n- id: AC-A-003`ntraceability:`n  - AC-A-009`n"
    Set-Content (Join-Path $pr 'docs\requirements\features\FEAT-B-001.yaml') "id: FEAT-B-001`nstatus: READY`nacceptance:`n- id: AC-B-001`n- id: AC-B-002`n"
    Set-Content (Join-Path $pr 'docs\requirements\templates\target.yaml') "id: FEAT-TEMPLATE-000`nstatus: DRAFT`nacceptance:`n- id: AC-T-001`n"
    # The not-READY count leaves out RETIRED files, the fictional sample package and the blank templates: only
    # FEAT-D-001 counts (kit item IN-20261116025403-54ef).
    New-Item -ItemType Directory -Path (Join-Path $pr 'docs\requirements\RequirementDocumentExample') -Force | Out-Null
    Set-Content (Join-Path $pr 'docs\requirements\features\FEAT-D-001.yaml') "id: FEAT-D-001`nstatus: DRAFT`nacceptance:`n- id: AC-D-001`n"
    Set-Content (Join-Path $pr 'docs\requirements\features\FEAT-R-001.yaml') "id: FEAT-R-001`nstatus: RETIRED`nacceptance:`n- id: AC-R-001`n- id: AC-R-002`n"
    Set-Content (Join-Path $pr 'docs\requirements\RequirementDocumentExample\FEAT-EXAMPLE-001.yaml') "id: FEAT-EXAMPLE-001`nstatus: REVIEW`nacceptance:`n- id: AC-E-001`n- id: AC-E-002`n- id: AC-E-003`n"
    $pT1 = CTask 'P1.T1' 'P1' 'ticketed' 5 @() ''; $pT1.why = @('builds the A loader', 'AC-A-001')
    $pT2 = CTask 'P1.T2' 'P1' 'planned' 5 @() ''; $pT2.why = @('x'); $pT2.tests = @('AC-A-002-B covers the refusal')
    $pT3 = CTask 'P1.T3' 'P1' 'planned' 5 @() ''; $pT3.why = @('x')
    New-Item -ItemType Directory -Path (Join-Path $pr '.streams\tickets') -Force | Out-Null
    Set-Content (Join-Path $pr '.streams\tickets\P1.T3.md') "# P1.T3`nProves AC-B-001 end to end."
    $pDoc = @{ requirements = 'C:\no-such-root\docs\requirements\'; groups = @(@{ id = 'P1'; name = 'plan'; state = 'released'; origin = 'plan'; scope = @{ include = @('FEAT-A-001') } }); tasks = @($pT1, $pT2, $pT3) }
    $pDoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $pr '.streams\tasks.json') -Encoding utf8
    $pj = (& "$S\Get-StreamStatus.ps1" -Repo $pr -Json | ConvertFrom-Json).leftToPlan
    Case 'left to plan counts READY clauses no row names, per group and in no group' ($pj.known -and [int]$pj.total -eq 2 -and [int]$pj.clauses -eq 5 -and [int]$pj.byGroup.P1.count -eq 1 -and [int]$pj.notInGroup -eq 1 -and (@($pj.unnamedIds.P1) -join ',') -eq 'AC-A-003' -and (@($pj.unnamedIds.none) -join ',') -eq 'AC-B-002' -and [int]$pj.notReadyClauses -eq 1 -and $pj.root -eq (Join-Path $pr 'docs\requirements')) ($pj | ConvertTo-Json -Compress -Depth 6)
    $pst = @(& "$S\Get-StreamStatus.ps1" -Repo $pr)
    Case 'the terminal tasks line carries left to plan and stays six lines' ($pst.Count -eq 6 -and ($pst | Where-Object { $_ -like 'tasks:*' }) -match '\| left to plan 2 of 5 clauses \(1 in no group\)$') ($pst -join ' / ')
    $ppg = Join-Path $Scratch 'plan-status.html'
    [void](& "$S\Build-StatusPage.ps1" -Repo $pr -Session status-p -Out $ppg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $pph = Get-Content -Raw $ppg
    Case 'the page shows the left to plan tile right after ready to author and left to author, the column and the no-group row' ($pph -match '<span>ready to author</span></div>\s*<div class="tile"[^>]*><b>\d+</b><span>left to author[^<]*</span></div>\s*<a class="tile" href="#left-to-plan"[^>]*><b>\d+</b><span>left to plan &middot; priority list' -and $pph -match '<th id="left-to-plan">Left to plan</th>' -and $pph -match '(?s)Not in any group.{0,600}?<td class="num" title="AC-B-002">1</td>' -and $pph -match '(?s)P1</span></td>.{0,1500}?<td class="num" title="AC-A-003">1</td>') (([regex]::Match($pph, 'planned</span>.{0,300}')).Value)
    # Totals line (owner asks 2026-10-16 and 2026-12-01 23:41 EST): one line under the Priority categories title, before
    # the table, labelled like the columns and summing the numbered priority-list rows only.
    $ptl = [regex]::Match($pph, '(?s)<h2>Priority categories</h2>\s*(?:<style>.*?</style>\s*)?<div class="cat-totals"[^>]*>(.*?)</div>\s*<style>.*?<table class="cats">')
    $ptv = [ordered]@{}; foreach ($m in [regex]::Matches($ptl.Groups[1].Value, '<span class="muted">([^<]+)</span> <b>([^<]+)</b>')) { $ptv[$m.Groups[1].Value] = $m.Groups[2].Value }
    $ptSum = @(0) * 9
    foreach ($fr in [regex]::Matches($pph, '(?s)<tr>\s*<td class="name">\d+\. .*?</tr>')) {
        $fv = @([regex]::Matches($fr.Value, '<td class="num[^"]*"[^>]*>(\d+)<') | ForEach-Object { [int]$_.Groups[1].Value })
        for ($i = 0; $i -lt 9; $i++) { $ptSum[$i] += $fv[$i] }
    }
    Case 'the categories totals line sits under the title, labelled like the columns, and sums the priority-list rows' ($ptl.Success -and (@($ptv.Keys) -join ',') -eq 'Done,To go,Waiting,Free,Authoring,Ticketed,Building,Built,Blocked,Left to plan' -and (@($ptv.Values)[0..8] -join ',') -eq ($ptSum -join ',')) "line: $(@($ptv.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ') rows: $($ptSum -join ',')"
    # Section tiles (owner 2026-12-02 09:06 EST): every section below the line carries its own tile strip, counting the
    # rows of that section's groups and no other.
    $sT1 = CTask 'P2.T1' 'P2' 'planned' 5 @() ''; $sT2 = CTask 'P2.T2' 'P2' 'built' 5 @() ''
    $sT3 = CTask 'P3.T1' 'P3' 'ticketed' 5 @() ''
    $sDoc = @{ requirements = $pDoc.requirements; groups = @($pDoc.groups + @(@{ id = 'P2'; name = 'paused'; state = 'released'; origin = 'plan' }, @{ id = 'P3'; name = 'v2: later'; state = 'released'; origin = 'plan' })); tasks = @($pDoc.tasks + @($sT1, $sT2, $sT3)) }
    $sDoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $pr '.streams\tasks.json') -Encoding utf8
    [void](& "$S\Build-StatusPage.ps1" -Repo $pr -Session status-p -Out $ppg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $sph = Get-Content -Raw $ppg
    $sTop = [regex]::Match($sph, '<b>(\d+)</b><span>tasks &middot; priority list').Groups[1].Value
    $sBl = [regex]::Match($sph, '(?s)<tr class="prio-line"><td[^>]*>Below the line<div class="tiles sect-tiles"><div class="tile"><b>(\d+)</b>.*?<b>(\d+)</b><span>ready to author.*?<b>(\d+)</b><span>built<')
    $sV2 = [regex]::Match($sph, '(?s)<tr class="prio-ver"><td[^>]*>v2<div class="tiles sect-tiles"><div class="tile"><b>(\d+)</b>.*?<b>(\d+)</b><span>ticketed<')
    Case 'each section below the line carries tiles counting its own groups only' ($sTop -eq '3' -and $sBl.Success -and "$($sBl.Groups[1].Value),$($sBl.Groups[2].Value),$($sBl.Groups[3].Value)" -eq '2,1,1' -and $sV2.Success -and "$($sV2.Groups[1].Value),$($sV2.Groups[2].Value)" -eq '1,1') "top $sTop below $($sBl.Groups[1].Value),$($sBl.Groups[2].Value),$($sBl.Groups[3].Value) v2 $($sV2.Groups[1].Value),$($sV2.Groups[2].Value)"
    $pDoc.groups[0].state = 'closed'
    $pDoc | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $pr '.streams\tasks.json') -Encoding utf8
    $pj2 =(& "$S\Get-StreamStatus.ps1" -Repo $pr -Json | ConvertFrom-Json).leftToPlan
    $pst2 = @(& "$S\Get-StreamStatus.ps1" -Repo $pr)
    [void](& "$S\Build-StatusPage.ps1" -Repo $pr -Session status-p -Out $ppg -MirrorFile (Join-Path $Scratch 'no-mirror.txt'))
    $pph2 = Get-Content -Raw $ppg
    Case 'a closed group with a clause no row names makes left to plan unknown, with the reason, never a number' (-not $pj2.known -and $null -eq $pj2.total -and $pj2.reason -match 'closed group.*P1 1 of 3' -and ($pst2 | Where-Object { $_ -like 'tasks:*' }) -match '\| left to plan unknown: no row names every clause of a closed group' -and $pph2 -match '<a class="tile stall" href="#left-to-plan" title="[^"]*P1 1 of 3[^"]*"><b>\?</b>') "$($pj2 | ConvertTo-Json -Compress -Depth 6) | $($pst2 -join ' / ')"
    # Find-UnnamedClauses.ps1 (kit item IN-20261107230646-ea2e): a dry run lists the closed group's unnamed clause, -Apply
    # cuts one audit row in the open group naming it, the tile reads a number again, and a second run is CLEAN. A copy of
    # the repo, so the cases below keep their closed-group state.
    $pr5 = Join-Path $Scratch 'planrepo-unnamed'
    Copy-Item -Recurse -Force $pr $pr5
    $pDoc5 = Get-Content -Raw (Join-Path $pr5 '.streams\tasks.json') | ConvertFrom-Json -AsHashtable
    $pDoc5.groups += @{ id = 'P2'; name = 'next'; state = 'released'; origin = 'plan'; scope = @{ include = @() } }
    $pDoc5 | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $pr5 '.streams\tasks.json') -Encoding utf8
    $fu1 = @(& "$S\Find-UnnamedClauses.ps1" -Repo $pr5); $fux1 = $LASTEXITCODE
    $fu2 = @(& "$S\Find-UnnamedClauses.ps1" -Repo $pr5 -Session plan-u -Apply); $fux2 = $LASTEXITCODE
    $fuRow = @((Get-Content -Raw (Join-Path $pr5 '.streams\tasks.json') | ConvertFrom-Json -AsHashtable).tasks | Where-Object { $_.id -eq 'P2.T001' })
    $fuj = (& "$S\Get-StreamStatus.ps1" -Repo $pr5 -Json | ConvertFrom-Json).leftToPlan
    $fu3 = @(& "$S\Find-UnnamedClauses.ps1" -Repo $pr5 -Session plan-u -Apply); $fux3 = $LASTEXITCODE
    Case 'Find-UnnamedClauses lists, then cuts one audit row for a closed group''s unnamed clauses; the count is known again and a rerun is CLEAN' ($fux1 -eq 0 -and ($fu1 -join ' ') -match 'UNNAMED P1 1: AC-A-003' -and ($fu1 -join ' ') -match 'DRY 1 clause' -and ($fu1 -join ' ') -notmatch 'none' -and $fux2 -eq 0 -and ($fu2 -join ' ') -match 'CUT P2\.T001 1 clause\(s\) in P2' -and $fuRow.Count -eq 1 -and (@($fuRow[0].why) -join ',') -eq 'AC-A-003' -and $fuRow[0].state -eq 'planned' -and (@($fuRow[0].writeSet) -join ',') -eq 'docs/audit/P2.T001-UNNAMED-CLAUSES.md' -and $fuj.known -and $fux3 -eq 0 -and ($fu3 -join ' ') -match 'CLEAN') "dry=$($fu1 -join ' | ') apply=$($fu2 -join ' | ') rerun=$($fu3 -join ' | ') ltp=$($fuj | ConvertTo-Json -Compress -Depth 4)"
    # A clause stream-adhoc built in a closed group has no row; its request file names it, and it counts as planned only
    # once a commit '<Id>: ...' is on HEAD (kit item IN-20261012012612-8ef6).
    New-Item -ItemType Directory -Path (Join-Path $pr '.streams\adhoc') -Force | Out-Null
    Set-Content (Join-Path $pr '.streams\adhoc\ADHOC-20261011-1.md') "# ADHOC-20261011-1`n- REQ-A-003 + AC-A-003 (FEAT-A-001)"
    $pj3 = (& "$S\Get-StreamStatus.ps1" -Repo $pr -Json | ConvertFrom-Json).leftToPlan
    git -C $pr commit -q --allow-empty -m 'ADHOC-20261011-1: adds AC-A-003'
    $pj4 = (& "$S\Get-StreamStatus.ps1" -Repo $pr -Json | ConvertFrom-Json).leftToPlan
    Case 'a clause named by a COMMITTED stream-adhoc request counts as planned; an uncommitted request names nothing' (-not $pj3.known -and $pj3.reason -match 'P1 1 of 3' -and $pj4.known -and [int]$pj4.total -eq 1 -and [int]$pj4.byGroup.P1.count -eq 0 -and (@($pj4.unnamedIds.none) -join ',') -eq 'AC-B-002') "before=$($pj3 | ConvertTo-Json -Compress -Depth 6) after=$($pj4 | ConvertTo-Json -Compress -Depth 6)"
    # A request the owner committed by hand under another subject carries 'Landed: <commit>'; it counts only while that
    # commit is an ancestor of HEAD (kit item IN-20261106141247-f54b).
    $orphan = git -C $pr commit-tree -m 'side' (git -C $pr rev-parse 'HEAD^{tree}')
    Set-Content (Join-Path $pr '.streams\adhoc\ADHOC-20261011-2.md') "# ADHOC-20261011-2`n- AC-B-002`nLanded: $orphan"
    $pj5 = (& "$S\Get-StreamStatus.ps1" -Repo $pr -Json | ConvertFrom-Json).leftToPlan
    Set-Content (Join-Path $pr '.streams\adhoc\ADHOC-20261011-2.md') "# ADHOC-20261011-2`n- AC-B-002`nLanded: $(git -C $pr rev-parse HEAD)"
    $pj6 = (& "$S\Get-StreamStatus.ps1" -Repo $pr -Json | ConvertFrom-Json).leftToPlan
    Case 'a Landed: commit on HEAD names the request clauses; a commit off HEAD names nothing' ($pj5.known -and [int]$pj5.total -eq 1 -and $pj6.known -and [int]$pj6.total -eq 0) "offHead=$($pj5 | ConvertTo-Json -Compress -Depth 6) onHead=$($pj6 | ConvertTo-Json -Compress -Depth 6)"
    $pn = (& "$S\Get-StreamStatus.ps1" -Repo $lr -Json | ConvertFrom-Json).leftToPlan
    Case 'a repo with no requirements folder reads left to plan unknown' (-not $pn.known -and $pn.reason -match '^no requirements folder: ') ($pn | ConvertTo-Json -Compress -Depth 6)

    # ---- dependency review (2026-10-18): dependsWhy defaults, the DEP-MOVED cascade, BASE-STALE at integration, the
    # focus dependency closure and the DEP-REVIEW flag. Its own repo: D1.A (a.txt) <- D1.B (b.txt) <- D2.X, D2.Y; D1.C
    # shares a.txt with D1.A and follows mockup D1.M; D1.E shares b.txt with D1.B.
    $dr = Join-Path $Scratch 'deprepo'; New-Item -ItemType Directory -Path $dr -Force | Out-Null
    git -C $dr init -q -b main; git -C $dr config user.email t@t; git -C $dr config user.name t; Grant-GitPolicy $dr
    foreach ($f in 'a', 'b', 'c', 'd', 'e') { Set-Content (Join-Path $dr "$f.txt") "$f base" }
    git -C $dr add -A; git -C $dr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $dr | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $dr '.streams\graders') -Force | Out-Null
    Grader (Join-Path $dr '.streams\graders\D1.A.ps1') 'a.txt' 'DONE-A'
    Grader (Join-Path $dr '.streams\graders\D1.B.ps1') 'b.txt' 'DONE-B'
    $DArt = { param($id) @{ ticket = ".streams\tickets\$id.md"; grader = ".streams\graders\$id.ps1" } }
    $dplan = @{
        groups = @(@{ id = 'D1'; name = 'dep'; state = 'released'; scope = @{ include = @('F-D') }; origin = 'plan' }, @{ id = 'D2'; name = 'later'; state = 'released'; scope = @{ include = @('F-E') }; origin = 'plan' })
        tasks  = @(
            @{ id = 'D1.A'; group = 'D1'; title = 'A'; why = @('AC-A'); kind = 'code'; writeSet = @('a.txt'); dependsOn = @(); estMinutes = 10; artifacts = (& $DArt 'D1.A') }
            @{ id = 'D1.B'; group = 'D1'; title = 'B'; why = @('AC-B'); kind = 'code'; writeSet = @('b.txt'); dependsOn = @('D1.A'); estMinutes = 10; artifacts = (& $DArt 'D1.B') }
            @{ id = 'D1.M'; group = 'D1'; title = 'mock'; why = @('AC-M'); kind = 'mockup'; writeSet = @('Documentation/mockups/D1.M/'); dependsOn = @(); estMinutes = 5 }
            @{ id = 'D1.C'; group = 'D1'; title = 'C'; why = @('AC-C'); kind = 'code'; writeSet = @('a.txt', 'c.txt'); dependsOn = @('D1.A', 'D1.M'); dependsWhy = @{ 'D1.A' = 'uses the A type' }; estMinutes = 10 }
            @{ id = 'D1.E'; group = 'D1'; title = 'E'; why = @('AC-E'); kind = 'code'; writeSet = @('b.txt'); dependsOn = @('D1.B'); estMinutes = 10 }
            @{ id = 'D1.T9'; group = 'D1'; title = 'suites'; why = @('AC-A'); kind = 'integration'; writeSet = @(); dependsOn = @('D1.A', 'D1.B', 'D1.C', 'D1.E', 'D1.M'); estMinutes = 5 }
            @{ id = 'D2.X'; group = 'D2'; title = 'X'; why = @('AC-X'); kind = 'code'; writeSet = @('d.txt'); dependsOn = @('D1.B'); estMinutes = 10; artifacts = (& $DArt 'D2.X') }
            @{ id = 'D2.Y'; group = 'D2'; title = 'Y'; why = @('AC-Y'); kind = 'code'; writeSet = @('e.txt'); dependsOn = @('D1.B'); estMinutes = 10; artifacts = (& $DArt 'D2.Y') }
            @{ id = 'D2.T9'; group = 'D2'; title = 'suites2'; why = @('AC-X'); kind = 'integration'; writeSet = @(); dependsOn = @('D2.X', 'D2.Y'); estMinutes = 5 }
        ) }
    $dpf = Join-Path $Scratch 'depplan.json'; $dplan | ConvertTo-Json -Depth 10 | Set-Content $dpf
    $dadd = @(& "$S\Add-Tasks.ps1" -Repo $dr -Role plan -Session plan-d -File $dpf)
    Case 'deps: the plan with dependsWhy is accepted' ($LASTEXITCODE -eq 0) ($dadd -join ' | ')
    $dw = @{}; foreach ($id in 'D1.B', 'D1.C', 'D1.E', 'D1.T9', 'D2.X') { $dw[$id] = (T $dr $id).dependsWhy }
    # Stored dependsWhy = planner text only; the mechanical classes are derived (lib Get-DependsWhy), never stored.
    Case 'deps: dependsWhy stores the planner text only - mechanical edges (mockup, shared file, group order) and unstated ones have no entry' (
        $dw['D1.C']['D1.A'] -eq 'uses the A type' -and @($dw['D1.C'].Keys).Count -eq 1 -and
        @($dw['D1.B'].Keys).Count -eq 0 -and @($dw['D1.E'].Keys).Count -eq 0 -and @($dw['D1.T9'].Keys).Count -eq 0 -and @($dw['D2.X'].Keys).Count -eq 0) (($dw | ConvertTo-Json -Compress -Depth 4))
    . (Join-Path $S 'lib\Streams.ps1')
    $dAll = (Get-Content -Raw (Join-Path $dr '.streams\tasks.json') | ConvertFrom-Json -AsHashtable -Depth 20).tasks
    $dcls = @((Get-DependsWhy (T $dr 'D1.B') 'D1.A' $dAll), (Get-DependsWhy (T $dr 'D1.C') 'D1.A' $dAll), (Get-DependsWhy (T $dr 'D1.C') 'D1.M' $dAll), (Get-DependsWhy (T $dr 'D1.E') 'D1.B' $dAll), (Get-DependsWhy (T $dr 'D1.T9') 'D1.A' $dAll), (Get-DependsWhy (T $dr 'D2.X') 'D1.B' $dAll))
    Case 'deps: Get-DependsWhy derives unstated / planner text / mockup first / shared file / group order / unstated' (($dcls -join '|') -eq 'unstated|uses the A type|mockup first|shared file|group order|unstated') ($dcls -join '|')
    @{ note = 'why'; edits = @(@{ task = 'D2.X'; dependsWhy = @{ 'D1.B' = 'reads the B table' }; release = 'keep' }) } | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Scratch 'depwhy.json')
    $drv = @(& "$S\Revise-Task.ps1" -Repo $dr -Session plan-d -File (Join-Path $Scratch 'depwhy.json'))
    Case 'deps: Revise-Task states a reason for an existing edge' ($LASTEXITCODE -eq 0 -and (T $dr 'D2.X').dependsWhy['D1.B'] -eq 'reads the B table') ($drv -join ' | ')
    @{ note = 'bad'; edits = @(@{ task = 'D2.X'; dependsWhy = @{ 'D1.A' = 'no such edge' }; release = 'keep' }) } | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Scratch 'depwhy2.json')
    $drv2 = @(& "$S\Revise-Task.ps1" -Repo $dr -Session plan-d -File (Join-Path $Scratch 'depwhy2.json'))
    Case 'deps: a reason for an edge the row does not hold is refused' ($LASTEXITCODE -eq 2 -and ($drv2 -join ' ') -match 'DEPWHY-NO-EDGE D2\.X') ($drv2 -join ' | ')
    # build A, start B on top of it, bounce A while B builds: B gets the DEP-MOVED note
    $da = & "$S\Claim-Task.ps1" -Repo $dr -Role build -Session build-da | ConvertFrom-Json
    Case 'deps: A claims first' ($da.id -eq 'D1.A') $da.id
    $dwa = & "$S\New-TaskWorktree.ps1" -Repo $dr -Task D1.A -Session build-da -WorktreeRoot $wtRoot | Select-Object -Last 1
    Set-Content (Join-Path $dwa 'a.txt') 'a DONE-A v1'
    & "$S\Export-TaskPatch.ps1" -Repo $dr -Task D1.A -Worktree $dwa | Out-Null
    & "$S\Update-Task.ps1" -Repo $dr -Task D1.A -Role build -Session build-da -To built -Release -Artifacts @{ patch = '.streams\patches\D1.A.patch' } | Out-Null
    $db = & "$S\Claim-Task.ps1" -Repo $dr -Role build -Session build-db | ConvertFrom-Json
    Case 'deps: B claims once A is built' ($db.id -eq 'D1.B') $db.id
    $dwb = & "$S\New-TaskWorktree.ps1" -Repo $dr -Task D1.B -Session build-db -WorktreeRoot $wtRoot | Select-Object -Last 1
    Case 'deps: B base records the stacked A patch hash' (@(@((T $dr 'D1.B').base.deps) -match '^D1\.A\.patch:[0-9A-F]{16}$').Count -eq 1) (@((T $dr 'D1.B').base.deps) -join ',')
    $bounce = @(& "$S\Update-Task.ps1" -Repo $dr -Task D1.A -Role integrate -Session integ-d -To ticketed -Note 'test bounce of A')
    $bh = (T $dr 'D1.B').history | Select-Object -Last 1
    Case 'deps: bouncing a built dependency notes DEP-MOVED on its building dependent' (($bounce -join ' ') -match 'DEP-MOVED noted on building dependent\(s\): D1\.B' -and $bh.note -like 'DEP-MOVED D1.A built -> ticketed*' -and (T $dr 'D1.B').state -eq 'building') "$($bounce -join ' | ') :: $($bh.note)"
    $sjd = & "$S\Get-StreamStatus.ps1" -Repo $dr -Json | ConvertFrom-Json
    Case 'deps: the board flags the building row whose dependency moved' (@(@($sjd.flags) -match '^DEP-MOVED D1\.B ').Count -eq 1) (@($sjd.flags) -join ' | ')
    Set-Content (Join-Path $dwb 'b.txt') 'b DONE-B'
    & "$S\Export-TaskPatch.ps1" -Repo $dr -Task D1.B -Worktree $dwb | Out-Null
    & "$S\Update-Task.ps1" -Repo $dr -Task D1.B -Role build -Session build-db -To built -Release -Artifacts @{ patch = '.streams\patches\D1.B.patch' } | Out-Null
    $dPatchA1 = [IO.File]::ReadAllBytes((Join-Path $dr '.streams\patches\D1.A.patch'))
    # A is rebuilt with different content and lands; B's base stacked the old A, so B is BASE-STALE, patch kept
    $da2 = & "$S\Claim-Task.ps1" -Repo $dr -Role build -Session build-da2 | ConvertFrom-Json
    Case 'deps: A is claimable again after the bounce' ($da2.id -eq 'D1.A') $da2.id
    $dwa2 = & "$S\New-TaskWorktree.ps1" -Repo $dr -Task D1.A -Session build-da2 -WorktreeRoot $wtRoot | Select-Object -Last 1
    Set-Content (Join-Path $dwa2 'a.txt') 'a DONE-A v2 rebuilt'
    & "$S\Export-TaskPatch.ps1" -Repo $dr -Task D1.A -Worktree $dwa2 | Out-Null
    & "$S\Update-Task.ps1" -Repo $dr -Task D1.A -Role build -Session build-da2 -To built -Release -Artifacts @{ patch = '.streams\patches\D1.A.patch' } | Out-Null
    # B still reads built on the old A patch: a row waiting on B cannot lay its base, so no build claim offers it, and
    # the board names B. Putting the old A patch back shows the changed patch is the only reason.
    $dcfg0 = Join-Path $dr '.streams\config.json'
    Set-Content -LiteralPath $dcfg0 -Encoding utf8 -Value '{ "focus": { "groups": ["D2"] } }'
    . "$S\lib\Streams.ps1"; . "$S\lib\Inbox.ps1"
    $dP0 = Get-StreamPaths $dr
    $dclD = Get-Claimable $dP0 (J $dr) 'build' @{}
    Case 'deps: a row on a built dependency whose stacked patch changed is not offered' ($dclD.ids -notcontains 'D2.X' -and @($dclD.waiting | ForEach-Object { $_.id }) -contains 'D2.X') "ids $($dclD.ids -join ',')"
    $dclR = @(& "$S\Claim-Task.ps1" -Repo $dr -Role build -Session build-dx -Task D2.X 2>&1) -join ' '
    Case 'deps: a claim by name of that row is refused, naming the changed patch' ($dclR -match 'REFUSED-TASK D2\.X .*patch that has changed') $dclR
    $sjd2 = & "$S\Get-StreamStatus.ps1" -Repo $dr -Json | ConvertFrom-Json
    $dRoot = @($sjd2.claimable.roots | Where-Object { $_.id -eq 'D1.B' })
    Case 'deps: the board names that built dependency as the root and says what it needs' ($dRoot.Count -eq 1 -and $dRoot[0].need -match 'base changed') ($sjd2.claimable.roots | ConvertTo-Json -Compress)
    $dIdle = @(& "$S\Start-StreamRunner.ps1" -Repo $dr -Role build -DryRun 2>&1 | ForEach-Object { "$_" }) -join ' '
    Case 'deps: the idle report says the dependency is built on a changed patch' ($dIdle -match 'D1\.B \[built on a changed D1\.A\.patch') $dIdle
    $dPatchA2 = [IO.File]::ReadAllBytes((Join-Path $dr '.streams\patches\D1.A.patch'))
    [IO.File]::WriteAllBytes((Join-Path $dr '.streams\patches\D1.A.patch'), $dPatchA1)
    $dclO = Get-Claimable $dP0 (J $dr) 'build' @{}
    Case 'deps: with the stacked patch unchanged the same row is offered' ($dclO.ids -contains 'D2.X') "ids $($dclO.ids -join ',')"
    [IO.File]::WriteAllBytes((Join-Path $dr '.streams\patches\D1.A.patch'), $dPatchA2)
    Remove-Item -LiteralPath $dcfg0
    & "$S\Enter-Integrator.ps1" -Repo $dr -Session integ-d | Out-Null
    $di1 = @(& "$S\Integrate-Patch.ps1" -Repo $dr -Session integ-d)
    Case 'deps: the rebuilt A integrates' ($di1[0] -eq 'INTEGRATED D1.A') ($di1 -join ' | ')
    $di2 = @(& "$S\Integrate-Patch.ps1" -Repo $dr -Session integ-d)
    $tb = T $dr 'D1.B'
    Case 'deps: B built on the old A patch is BASE-STALE, ticketed, patch kept, main untouched' (($di2 -join ' ') -match '^BASE-STALE D1\.B \(D1\.A \(D1\.A\.patch was [0-9A-F]{16}, now [0-9A-F]{16}\)\)' -and $tb.state -eq 'ticketed' -and (Test-Path (Join-Path $dr '.streams\patches\D1.B.patch')) -and (($tb.history | Select-Object -Last 1).note -like 'BASE-STALE:*') -and (Get-Content -Raw (Join-Path $dr 'b.txt')).Trim() -eq 'b base') ($di2 -join ' | ')
    Case 'deps: BASE-STALE is logged as a decision' ((Get-Content -Raw (Join-Path $dr '.streams\decisions.md')) -match 'BASE-STALE D1\.B to ticketed')
    # focus closure: the owner names D2 only; D2.X and D2.Y wait on D1.B (ticketed, group D1), so D1.B is pulled into the
    # focus set and offered to a builder, and the board says so. D1.C (nobody in D2 needs it) stays frozen.
    $dcfg = Join-Path $dr '.streams\config.json'
    Set-Content -LiteralPath $dcfg -Encoding utf8 -Value '{ "focus": { "groups": ["D2"] } }'
    . "$S\lib\Streams.ps1"
    $dP = Get-StreamPaths $dr
    $dfc = Get-FocusClosure (J $dr) $dP
    Case 'deps: focus closure pulls an unlisted earlier-group dependency in, and nothing else of its group' ($dfc.set.Contains('D1.B') -and $dfc.set.Contains('D2.X') -and -not $dfc.set.Contains('D1.C') -and -not $dfc.set.Contains('D1.E') -and $dfc.pulled['D1.B'] -in @('D2.X', 'D2.Y')) "set=$($dfc.set -join ',') pulled=$(@($dfc.pulled.Keys) -join ',')"
    # A READ-FIRST heading is copied with its whole section, a READ FIRST line with its paragraph only.
    $rfT = Join-Path $Scratch 'readfirst-heading.md'
    Set-Content -LiteralPath $rfT -Value @('# T', '', '## Order (read first)', '', 'Para one.', '', '- bullet one', '  continued', '', '### Sub', 'sub text', '', '## What', 'Body text.')
    $rfH = @(Get-TicketReadFirst $rfT)
    Case 'READ-FIRST: a heading is copied with its section up to the next same-level heading' ($rfH.Count -eq 9 -and $rfH[0] -eq '## Order (read first)' -and ($rfH -contains 'Para one.') -and ($rfH -contains '  continued') -and ($rfH -contains 'sub text') -and -not ($rfH -contains 'Body text.') -and $rfH[-1] -eq 'sub text') "lines=$($rfH.Count): $($rfH -join ' / ')"
    Set-Content -LiteralPath $rfT -Value @('# T', '', '**BUILDER, READ FIRST: change', 'the check.**', '', 'Body text.')
    $rfP = @(Get-TicketReadFirst $rfT)
    Case 'READ-FIRST: a plain READ FIRST line is copied with its paragraph only' ($rfP.Count -eq 2 -and $rfP[1] -eq 'the check.**') "lines=$($rfP.Count): $($rfP -join ' / ')"
    Case 'READ-FIRST: a missing ticket gives nothing' (@(Get-TicketReadFirst (Join-Path $Scratch 'no-such-ticket.md')).Count -eq 0)
    $dcl = & "$S\Claim-Task.ps1" -Repo $dr -Role build -Session build-dfocus | ConvertFrom-Json
    Case 'deps: with focus D2 a builder is offered the pulled D1 dependency' ($dcl.id -eq 'D1.B') "$($dcl.id)"
    & "$S\Update-Task.ps1" -Repo $dr -Task D1.B -Role build -Session build-dfocus -To ticketed -Release -Note 'test: release' | Out-Null
    $env:STREAM_DEP_REVIEW_MIN_DAYS = '0'
    $sjf = & "$S\Get-StreamStatus.ps1" -Repo $dr -Json | ConvertFrom-Json
    Remove-Item Env:\STREAM_DEP_REVIEW_MIN_DAYS -ErrorAction SilentlyContinue
    Case 'deps: the board flags FOCUS-PULL with the pulled row and the focus row that needs it' (@(@($sjf.flags) -match '^FOCUS-PULL 1 row\(s\) .*D1\.B \(D1 ticketed, for D2\.[XY]\)').Count -eq 1) (@($sjf.flags) -join ' | ')
    # D2.Y -> D1.B is unstated (D2.X's reason was stated above), so one waiter: under the threshold of two. State D2.X's
    # back to unstated and both wait on an unstated edge: DEP-REVIEW names the dependency and both rows.
    Case 'deps: DEP-REVIEW stays quiet while only one row waits on an unstated edge' (-not @(@($sjf.flags) -match '^DEP-REVIEW').Count) (@($sjf.flags) -join ' | ')
    @{ note = 'unstate'; edits = @(@{ task = 'D2.X'; dependsWhy = @{ 'D1.B' = '' }; release = 'keep' }) } | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Scratch 'depwhy3.json')
    & "$S\Revise-Task.ps1" -Repo $dr -Session plan-d -File (Join-Path $Scratch 'depwhy3.json') | Out-Null
    $env:STREAM_DEP_REVIEW_MIN_DAYS = '0'
    $sjg = & "$S\Get-StreamStatus.ps1" -Repo $dr -Json | ConvertFrom-Json
    Remove-Item Env:\STREAM_DEP_REVIEW_MIN_DAYS -ErrorAction SilentlyContinue
    Case 'deps: DEP-REVIEW names the unstated root holding two ticketed rows, with both edges' (@(@($sjg.flags) -match '^DEP-REVIEW: 1 root\(s\) .*D1\.B \(2: D2\.[XY]->D1\.B, D2\.[XY]->D1\.B\)').Count -eq 1 -and @($sjg.depReview).Count -eq 1 -and $sjg.depReview[0].root -eq 'D1.B') (@($sjg.flags) -join ' | ')
    $sjh = & "$S\Get-StreamStatus.ps1" -Repo $dr -Json | ConvertFrom-Json
    Case 'deps: DEP-REVIEW waits out its day threshold by default' (-not @(@($sjh.flags) -match '^DEP-REVIEW').Count) (@($sjh.flags) -join ' | ')
    Remove-Item -LiteralPath $dcfg -Force
    # B rebuilt on the landed A restores its kept patch and integrates clean: no drift once the dependency is on main
    $db2 = & "$S\Claim-Task.ps1" -Repo $dr -Role build -Session build-db2 | ConvertFrom-Json
    Case 'deps: B claims again on the true base' ($db2.id -eq 'D1.B') $db2.id
    $dwb2 = & "$S\New-TaskWorktree.ps1" -Repo $dr -Task D1.B -Session build-db2 -WorktreeRoot $wtRoot | Select-Object -Last 1
    $drs = & "$S\Restore-TaskPatch.ps1" -Repo $dr -Task D1.B -Worktree $dwb2
    Case 'deps: the kept patch restores onto the new base' ($LASTEXITCODE -eq 0 -and "$drs" -like 'APPLIED *' -and (Get-Content -Raw (Join-Path $dwb2 'a.txt')) -match 'v2 rebuilt') "$drs"
    & "$S\Export-TaskPatch.ps1" -Repo $dr -Task D1.B -Worktree $dwb2 | Out-Null
    & "$S\Update-Task.ps1" -Repo $dr -Task D1.B -Role build -Session build-db2 -To built -Release -Artifacts @{ patch = '.streams\patches\D1.B.patch' } | Out-Null
    $di3 = @(& "$S\Integrate-Patch.ps1" -Repo $dr -Session integ-d)
    Case 'deps: B integrates once its base is true (no base.deps left to drift)' ($di3[0] -eq 'INTEGRATED D1.B') ($di3 -join ' | ')
    foreach ($w in @(git -C $dr worktree list --porcelain | Where-Object { $_ -like 'worktree *' } | Select-Object -Skip 1)) { git -C $dr worktree remove --force ($w.Substring(9)) 2>&1 | Out-Null }

    # DEP-REVIEW (kit item IN-20261018144658-c28b): unstated edges whose root holds 2+ ticketed rows waiting 2+ days.
    $dr = Join-Path $Scratch 'depreview'; New-Item -ItemType Directory -Path $dr -Force | Out-Null
    git -C $dr init -q -b main; Set-Content (Join-Path $dr 'x.txt') 'x'; git -C $dr add -A; git -C $dr -c user.email=t@t -c user.name=t commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $dr | Out-Null
    $dOld = (Get-Date).ToUniversalTime().AddDays(-3).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $dRoot = CTask 'D1.T1' 'D1' 'planned' 5 @() ''
    $dM = CTask 'D1.T2' 'D1' 'ticketed' 5 @('D1.T1') ''; $dM.history[0].at = $dOld
    $dA = CTask 'D1.T3' 'D1' 'ticketed' 5 @('D1.T2') ''; $dA.history[0].at = $dOld
    $dB = CTask 'D1.T4' 'D1' 'ticketed' 5 @('D1.T1') ''; $dB.history[0].at = $dOld
    $dS = CTask 'D1.T5' 'D1' 'ticketed' 5 @('D1.T1') ''; $dS.history[0].at = $dOld; $dS.dependsWhy = @{ 'D1.T1' = 'reads its table' }
    $dN = CTask 'D1.T6' 'D1' 'ticketed' 5 @('D1.T1') ''; $dN.title = 'after D1.T1 lands'; $dN.history[0].at = $dOld
    $dF = CTask 'D1.T7' 'D1' 'ticketed' 5 @('D1.T1') ''
    @{ groups = @(@{ id = 'D1'; name = 'd'; state = 'released'; origin = 'plan' }); tasks = @($dRoot, $dM, $dA, $dB, $dS, $dN, $dF) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dr '.streams\tasks.json') -Encoding utf8
    $dj = & "$S\Get-StreamStatus.ps1" -Repo $dr -Json | ConvertFrom-Json
    $dv = @($dj.depReview)
    Case 'DEP-REVIEW lists a root holding 2+ old ticketed rows behind unstated edges; stated, title-named and fresh edges do not count' ($dv.Count -eq 1 -and $dv[0].root -eq 'D1.T1' -and ((@($dv[0].waiters) | Sort-Object) -join ',') -eq 'D1.T2,D1.T3,D1.T4' -and @($dj.flags | Where-Object { $_ -like 'DEP-REVIEW: 1 root(s)*D1.T1 (3: *' }).Count -eq 1) ($dj.depReview | ConvertTo-Json -Compress -Depth 5)
    $dB.dependsWhy = @{ 'D1.T1' = 'x' }; $dM.dependsWhy = @{ 'D1.T1' = 'y' }
    @{ groups = @(@{ id = 'D1'; name = 'd'; state = 'released'; origin = 'plan' }); tasks = @($dRoot, $dM, $dA, $dB, $dS, $dN, $dF) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dr '.streams\tasks.json') -Encoding utf8
    $dj2 = & "$S\Get-StreamStatus.ps1" -Repo $dr -Json | ConvertFrom-Json
    Case 'DEP-REVIEW stays quiet when a root has fewer than 2 waiters behind unstated edges' (@($dj2.depReview).Count -eq 0 -and @($dj2.flags | Where-Object { $_ -like 'DEP-REVIEW*' }).Count -eq 0) ($dj2.depReview | ConvertTo-Json -Compress -Depth 5)
    # Find-ArtificialBlockers (kit item IN-20261018044413-259b): a wait that runs only through a shared composition file
    # is a candidate; a wait on a row it shares no file with, or on a named hub, is logical and kept.
    $ar = Join-Path $Scratch 'artdeps'; New-Item -ItemType Directory -Path $ar -Force | Out-Null
    git -C $ar init -q -b main; Set-Content (Join-Path $ar 'x.txt') 'x'; git -C $ar add -A; git -C $ar -c user.email=t@t -c user.name=t commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $ar | Out-Null
    $aT1 = CTask 'A1.T1' 'A1' 'ticketed' 5 @() ''; $aT1.writeSet = @('src/Composition/Reg.cs')
    $aT2 = CTask 'A1.T2' 'A1' 'ticketed' 5 @('A1.T1') ''; $aT2.writeSet = @('src/Composition/Reg.cs', 'b.cs')
    $aT3 = CTask 'A1.T3' 'A1' 'ticketed' 5 @('A1.T1') ''; $aT3.writeSet = @('c.cs')
    $aT4 = CTask 'A1.T4' 'A1' 'ticketed' 5 @('A1.T1') ''; $aT4.writeSet = @('src/Composition/Reg.cs', 'd.cs')
    @{ groups = @(@{ id = 'A1'; name = 'a'; state = 'released'; origin = 'plan' }); tasks = @($aT1, $aT2, $aT3, $aT4) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $ar '.streams\tasks.json') -Encoding utf8
    $ao = @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar)
    $ah = @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar -Hubs 'A1.T1' -Session kit-test)
    $adec = Get-Content -Raw (Join-Path $ar '.streams\decisions.md')
    Case 'Find-ArtificialBlockers: a composition-file-only wait is a candidate, a no-shared-file wait is kept, a hub is never jumped' (($ao -match '^CANDIDATE composition\tA1\.T2 ahead of A1\.T1 \| src/Composition/Reg\.cs$').Count -eq 1 -and ($ao -match 'A1\.T3').Count -eq 0 -and ($ao -match '^CANDIDATE composition\tA1\.T4 ').Count -eq 1 -and $ao[-1] -match '^SUMMARY waiting 3 candidates 2 .*logical 1 ' -and ($ah -match '^CANDIDATE').Count -eq 0 -and $ah[-1] -match 'logical 3 ' -and $adec -match '\[kit-test\] Find-ArtificialBlockers: SUMMARY waiting 3 candidates 0') "plain: $($ao -join ' / ') hub: $($ah -join ' / ')"
    # Kit item IN-20261018144659-fdff: an edge with a dependsWhy reason is logical: never a candidate, never an EDGE line.
    $wT4 = CTask 'A1.T4' 'A1' 'ticketed' 5 @('A1.T1') ''; $wT4.writeSet = @('src/Composition/Reg.cs', 'd.cs'); $wT4.dependsWhy = @{ 'A1.T1' = 'reads the registration T1 adds' }
    $wT3 = CTask 'A1.T3' 'A1' 'ticketed' 5 @('A1.T1') ''; $wT3.writeSet = @('c.cs'); $wT3.dependsWhy = @{ 'A1.T1' = 'calls the API T1 adds' }
    @{ groups = @(@{ id = 'A1'; name = 'a'; state = 'released'; origin = 'plan' }); tasks = @($aT1, $aT2, $wT3, $wT4) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $ar '.streams\tasks.json') -Encoding utf8
    $wo = @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar)
    $wt = @(& "$S\Find-TestBlockers.ps1" -Repo $ar)
    Case 'Find-ArtificialBlockers / Find-TestBlockers: an edge with a dependsWhy reason is logical, never a candidate or a no-shared-file EDGE' (($wo -match '^CANDIDATE composition\tA1\.T2 ').Count -eq 1 -and ($wo -match '^CANDIDATE.*A1\.T4').Count -eq 0 -and $wo[-1] -match '^SUMMARY waiting 3 candidates 1 .*logical 2 ' -and ($wt -match '^EDGE no-shared-file\tA1\.T3').Count -eq 0) "fab: $($wo -join ' / ') ftb: $($wt -join ' / ')"
    # Kit item IN-20261018194608-2617: a stated reason that only names the shared file order is still a file-order edge.
    $fT4 = CTask 'A1.T4' 'A1' 'ticketed' 5 @('A1.T1') ''; $fT4.writeSet = @('src/Composition/Reg.cs', 'd.cs'); $fT4.dependsWhy = @{ 'A1.T1' = 'file order: both write src/Composition/Reg.cs' }
    $fT2 = CTask 'A1.T2' 'A1' 'ticketed' 5 @('A1.T1') ''; $fT2.writeSet = @('src/Composition/Reg.cs', 'b.cs'); $fT2.dependsWhy = @{ 'A1.T1' = 'orders edits to shared src/Composition/Reg.cs' }
    @{ groups = @(@{ id = 'A1'; name = 'a'; state = 'released'; origin = 'plan' }); tasks = @($aT1, $fT2, $wT3, $fT4) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $ar '.streams\tasks.json') -Encoding utf8
    $fo = @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar)
    Case 'Find-ArtificialBlockers: a dependsWhy reason that only states file order (file order: / orders edits to) stays a file-order candidate' (($fo -match '^CANDIDATE composition\tA1\.T2 ').Count -eq 1 -and ($fo -match '^CANDIDATE composition\tA1\.T4 ').Count -eq 1 -and $fo[-1] -match '^SUMMARY waiting 3 candidates 2 .*logical 1 ') "fab: $($fo -join ' / ')"
    # -Apply (kit item IN-20261018051443-4d10): A1.T2 jumps A1.T1, A1.T1 now waits on A1.T2, A1.T5 (after A1.T2) keeps
    # its order after A1.T1 as an explicit edge, and A1.T4 / A1.T1 never jump a row moved in the same run.
    $aT5 = CTask 'A1.T5' 'A1' 'ticketed' 5 @('A1.T2') ''; $aT5.writeSet = @('b.cs')
    @{ groups = @(@{ id = 'A1'; name = 'a'; state = 'released'; origin = 'plan' }); tasks = @($aT1, $aT2, $aT3, $aT4, $aT5) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $ar '.streams\tasks.json') -Encoding utf8
    $aa = @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar -Apply -Session kit-test)
    $aDoc = Get-Content -Raw (Join-Path $ar '.streams\tasks.json') | ConvertFrom-Json
    $aDep = @{}; foreach ($t in $aDoc.tasks) { $aDep[$t.id] = (@($t.dependsOn) | Sort-Object) -join ',' }
    $adec2 = Get-Content -Raw (Join-Path $ar '.streams\decisions.md')
    # Since kit item IN-20261021154436-6273 A1.T1 (after A1.T2 by the apply) and A1.T4 (whose chain runs through that
    # applied edge) are no longer candidates in the same run, so nothing is skipped.
    Case 'Find-ArtificialBlockers -Apply flips a candidate, keeps every order through it explicit, and never jumps a row moved this run' (($aa -match '^APPLIED A1\.T2 ahead of A1\.T1$').Count -eq 1 -and ($aa -match '^(APPLIED|SKIPPED) A1\.T[14] ').Count -eq 0 -and $aa[-1] -match '^APPLY applied 1 skipped 0 claimable before \d+ after \d+$' -and $aDep['A1.T2'] -eq '' -and $aDep['A1.T1'] -eq 'A1.T2' -and $aDep['A1.T5'] -eq 'A1.T1,A1.T2' -and $aDep['A1.T4'] -eq 'A1.T1' -and $adec2 -match '\[kit-test\] Find-ArtificialBlockers: APPLY applied 1 ' -and @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar -Apply)[0] -eq 'REFUSED -Apply needs -Session') "out: $($aa -join ' / ') deps: $(@($aDep.GetEnumerator() | Sort-Object Key | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ')"
    # Kit item IN-20261021154436-6273: the edge -Apply wrote (A1.T1 after A1.T2) is kept on the next scan, so a second
    # -Apply never flips the pair back.
    $ar2 = @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar)
    $aj2 = @((& "$S\Find-ArtificialBlockers.ps1" -Repo $ar -Json | ConvertFrom-Json).rows | Where-Object id -eq 'A1.T1')
    Case 'Find-ArtificialBlockers: an edge an earlier -Apply wrote is never offered back (no oscillation)' (($ar2 -match '^CANDIDATE').Count -eq 0 -and $ar2[-1] -match '^SUMMARY waiting \d+ candidates 0 ' -and $aj2.Count -eq 1 -and $aj2[0].keptBecause -match '^A1\.T2 logical \(applied order\)$') "out: $($ar2 -join ' / ') T1: $($aj2 | ConvertTo-Json -Compress -Depth 4)"
    # Kit item IN-20261018071721-f123: a row whose title names the row it would jump states a logical order (kept), and
    # a building row is never jumped, directly or as an ancestor.
    $tT1 = CTask 'A1.T1' 'A1' 'ticketed' 5 @() ''; $tT1.writeSet = @('src/Composition/Reg.cs')
    $tT6 = CTask 'A1.T6' 'A1' 'ticketed' 5 @('A1.T1') ''; $tT6.writeSet = @('src/Composition/Reg.cs', 'e.cs'); $tT6.title = 'Extend the A1.T1 registry with e'
    $tT7 = CTask 'A1.T7' 'A1' 'building' 5 @() ''; $tT7.writeSet = @('src/Composition/Reg2.cs')
    $tT8 = CTask 'A1.T8' 'A1' 'ticketed' 5 @('A1.T7') ''; $tT8.writeSet = @('src/Composition/Reg2.cs', 'f.cs')
    $tT9 = CTask 'A1.T9' 'A1' 'ticketed' 5 @('A1.T8') ''; $tT9.writeSet = @('src/Composition/Reg2.cs', 'g.cs')
    @{ groups = @(@{ id = 'A1'; name = 'a'; state = 'released'; origin = 'plan' }); tasks = @($tT1, $tT6, $tT7, $tT8, $tT9) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $ar '.streams\tasks.json') -Encoding utf8
    $at = @(& "$S\Find-ArtificialBlockers.ps1" -Repo $ar)
    $atj = (& "$S\Find-ArtificialBlockers.ps1" -Repo $ar -Json | ConvertFrom-Json).rows
    $at6 = @($atj | Where-Object id -eq 'A1.T6')[0]
    Case 'Find-ArtificialBlockers: a wait on a row the title names is logical, and a building row is never jumped (direct or ancestor)' (($at -match '^CANDIDATE').Count -eq 0 -and $at[-1] -match '^SUMMARY waiting 3 candidates 0 ' -and $at6.keptBecause -match '^A1\.T1 logical \(named in title\)$' -and @($atj | Where-Object id -eq 'A1.T9')[0].keptBecause -match '^A1\.T7 landing') "out: $($at -join ' / ') rows: $($atj | ConvertTo-Json -Compress -Depth 4)"

    # Find-TestBlockers (kit item IN-20261018051443-6c23): a row whose test cannot pass for a reason outside it is
    # flagged and routed; a clean row is not; a wait on a row it shares no file with is listed for plan review.
    $br = Join-Path $Scratch 'testblk'; New-Item -ItemType Directory -Path $br -Force | Out-Null
    git -C $br init -q -b main; Set-Content (Join-Path $br 'x.txt') 'x'; git -C $br add -A; git -C $br -c user.email=t@t -c user.name=t commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $br | Out-Null
    $bT1 = CTask 'B1.T1' 'B1' 'ticketed' 5 @() ''; $bT1.writeSet = @('tests/Guard.cs')
    $bT2 = CTask 'B1.T2' 'B1' 'ticketed' 5 @() ''; $bT2.writeSet = @('b.cs')
    $bT3 = CTask 'B1.T3' 'B1' 'ticketed' 5 @('B1.T1') ''; $bT3.writeSet = @('c.cs'); $bT3.history += @{ at = '2026-10-18T00:00:00Z'; by = 'build-1'; to = 'ticketed'; note = 'A2 is already red on main' }
    $bT4 = CTask 'B1.T4' 'B1' 'ticketed' 5 @() ''; $bT4.writeSet = @('e.cs')
    New-Item -ItemType Directory -Path (Join-Path $br '.streams\tickets') -Force | Out-Null
    Set-Content (Join-Path $br '.streams\tickets\B1.T2.md') "A1: tests/Guard.cs passes. A2: needs dotnet dev-certs trusted."
    Set-Content (Join-Path $br '.streams\tickets\B1.T4.md') "A1: tests/E.cs passes."
    @{ groups = @(@{ id = 'B1'; name = 'b'; state = 'released'; origin = 'plan' }); tasks = @($bT1, $bT2, $bT3, $bT4) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $br '.streams\tasks.json') -Encoding utf8
    $bo = @(try { & "$S\Find-TestBlockers.ps1" -Repo $br -Session kit-test } catch { "THREW $_" })
    $bdec = Get-Content -Raw (Join-Path $br '.streams\decisions.md')
    Case 'Find-TestBlockers: a guard test, a live-stack prereq and red-on-main are flagged and routed; a clean row is not' (($bo -match '^FLAG guard-test\tB1\.T2 -> plan \| tests/Guard\.cs owned by B1\.T1; unordered$').Count -eq 1 -and ($bo -match '^FLAG live-stack\tB1\.T2 -> owner ').Count -eq 1 -and ($bo -match '^FLAG main-red\tB1\.T3 -> plan ').Count -eq 1 -and ($bo -match '^EDGE no-shared-file\tB1\.T3 -> B1\.T1 \(ticketed\) -> plan$').Count -eq 1 -and ($bo -match 'B1\.T4').Count -eq 0 -and $bo[-1] -match '^SUMMARY rows 4 flagged 2 \(main-red 1, live-stack 1, guard-test 1, stale-pin 0\) guard-later-group 0 edges-no-shared-file 1$' -and $bdec -match '\[kit-test\] Find-TestBlockers: SUMMARY rows 4') ($bo -join ' / ')

    # Kit item IN-20261018063247-abde: stale-pin takes only an unresolved STALE marker, never the bare word; a guard
    # test whose waiter is already ordered after its owner is not flagged, and the other orders are named.
    $cr = Join-Path $Scratch 'testblk2'; New-Item -ItemType Directory -Path $cr -Force | Out-Null
    git -C $cr init -q -b main; Set-Content (Join-Path $cr 'x.txt') 'x'; git -C $cr add -A; git -C $cr -c user.email=t@t -c user.name=t commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $cr | Out-Null
    $cT1 = CTask 'C1.T1' 'C1' 'ticketed' 5 @() ''; $cT1.writeSet = @('tests/Guard.cs')
    $cT2 = CTask 'C1.T2' 'C1' 'ticketed' 5 @('C1.T1') ''; $cT2.writeSet = @('b.cs')
    $cT3 = CTask 'C1.T3' 'C1' 'ticketed' 5 @('C1.T2') ''; $cT3.writeSet = @('c.cs')
    $cT4 = CTask 'C1.T4' 'C1' 'ticketed' 5 @('C1.T5') ''; $cT4.writeSet = @('tests/Own.cs')
    $cT5 = CTask 'C1.T5' 'C1' 'ticketed' 5 @() ''; $cT5.writeSet = @('e.cs')
    $cT3.history += @{ at = '2026-10-18T00:00:00Z'; by = 'coord'; to = 'planned'; note = 'plan revise:  -- STALE: c.cs since abc by C1.T9' }
    $cT3.history += @{ at = '2026-10-18T00:10:00Z'; by = 'author-1'; to = 'ticketed'; note = 'refresh: STALE c.cs since abc touch no clause' }
    $cT5.history += @{ at = '2026-10-18T00:00:00Z'; by = 'plan-1'; to = 'ticketed'; note = 'plan revise: stale order edge on C1.T9 dropped' }
    $cT6 = CTask 'C1.T6' 'C1' 'planned' 5 @() ''; $cT6.writeSet = @('f.cs')
    $cT6.history += @{ at = '2026-10-18T00:00:00Z'; by = 'activate'; to = 'planned'; note = 'STALE: f.cs since abc by C1.T9' }
    New-Item -ItemType Directory -Path (Join-Path $cr '.streams\tickets') -Force | Out-Null
    Set-Content (Join-Path $cr '.streams\tickets\C1.T3.md') "A1: tests/Guard.cs passes. A2: the stale alert banner shows."
    Set-Content (Join-Path $cr '.streams\tickets\C1.T5.md') "A1: tests/Own.cs passes."
    @{ groups = @(@{ id = 'C1'; name = 'c'; state = 'released'; origin = 'plan' }); tasks = @($cT1, $cT2, $cT3, $cT4, $cT5, $cT6) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $cr '.streams\tasks.json') -Encoding utf8
    $co = @(try { & "$S\Find-TestBlockers.ps1" -Repo $cr } catch { "THREW $_" })
    Case 'Find-TestBlockers: stale-pin only on an unresolved STALE marker; guard-test skips a waiter ordered after its owner and names the order' (($co -match '^FLAG stale-pin\tC1\.T6 -> author \| unresolved STALE note at ').Count -eq 1 -and ($co -match '^FLAG stale-pin').Count -eq 1 -and ($co -match '^FLAG guard-test\tC1\.T5 -> plan \| tests/Own\.cs owned by C1\.T4; owner after waiter$').Count -eq 1 -and ($co -match '^FLAG guard-test').Count -eq 1 -and $co[-1] -match 'guard-test 1, stale-pin 1\)') ($co -join ' / ')

    # Kit item IN-20261018212852-6c4d: a guard test owned by a LATER group's row cannot be ordered first (LATER-GROUP-DEP,
    # ruling IN-20261001193348-5979), so it is listed with route none and kept out of the plan-routed count.
    $tbL = Join-Path $Scratch 'testblk3'; New-Item -ItemType Directory -Path $tbL -Force | Out-Null
    git -C $tbL init -q -b main; Set-Content (Join-Path $tbL 'x.txt') 'x'; git -C $tbL add -A; git -C $tbL -c user.email=t@t -c user.name=t commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $tbL | Out-Null
    $tbL1 = CTask 'D1.T1' 'D1' 'ticketed' 5 @() ''; $tbL1.writeSet = @('a.cs')
    $tbL2 = CTask 'D1.T2' 'D1' 'ticketed' 5 @() ''; $tbL2.writeSet = @('tests/Early.cs')
    $tbL3 = CTask 'D1.T3' 'D1' 'ticketed' 5 @() ''; $tbL3.writeSet = @('c.cs')
    $tbL4 = CTask 'D2.T1' 'D2' 'ticketed' 5 @() ''; $tbL4.writeSet = @('tests/Later.cs')
    New-Item -ItemType Directory -Path (Join-Path $tbL '.streams\tickets') -Force | Out-Null
    Set-Content (Join-Path $tbL '.streams\tickets\D1.T1.md') "A1: tests/Later.cs passes."
    Set-Content (Join-Path $tbL '.streams\tickets\D1.T3.md') "A1: tests/Early.cs passes."
    @{ groups = @(@{ id = 'D1'; name = 'd1'; state = 'released'; origin = 'plan' }, @{ id = 'D2'; name = 'd2'; state = 'released'; origin = 'plan' }); tasks = @($tbL1, $tbL2, $tbL3, $tbL4) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $tbL '.streams\tasks.json') -Encoding utf8
    $tbLo = @(try { & "$S\Find-TestBlockers.ps1" -Repo $tbL } catch { "THREW $_" })
    Case 'Find-TestBlockers: a guard test owned by a later group is routed nowhere and not counted; a same-group owner still goes to plan' (($tbLo -match '^FLAG guard-test\tD1\.T1 -> none \| tests/Later\.cs owned by D2\.T1; later-group owner \(D2\)').Count -eq 1 -and ($tbLo -match '^FLAG guard-test\tD1\.T3 -> plan \| tests/Early\.cs owned by D1\.T2; unordered$').Count -eq 1 -and $tbLo[-1] -match '^SUMMARY rows 3 flagged 1 \(main-red 0, live-stack 0, guard-test 1, stale-pin 0\) guard-later-group 1 ') ($tbLo -join ' / ')

    # E4 timed-role backoff: an idle streak doubles the wait up to 20 minutes; integrate never backs off; no streak
    # keeps the interval.
    $bw = @((Get-RunnerWait 'plan' 300 0), (Get-RunnerWait 'plan' 300 1), (Get-RunnerWait 'plan' 300 3), (Get-RunnerWait 'status' 900 1), (Get-RunnerWait 'integrate' 600 5), (Get-RunnerWait 'coordinator' 1200 2))
    Case 'E4: an idle streak doubles a timed role''s wait up to 20 min; integrate keeps its cadence' (($bw -join ',') -eq '300,600,1200,1200,600,1200') ($bw -join ',')

    # ORDERED-BY-MERGE (kit item IN-20261018133755-8c9f): two unchained open rows sharing only an exact composition
    # file are ordered; one more shared ordinary file, or a wildcard over the composition file, is still UNORDERED.
    . (Join-Path $S 'lib\Board.ps1')
    $mo = @(
        (Test-MergeOrderedOverlap @('src/App/Program.cs', 'src/a.cs') @('src\App\Program.cs', 'src/b.cs')),
        (Test-MergeOrderedOverlap @('src/Coordinator/CoordinatorModule.cs', 'src/a.cs') @('src/Coordinator/CoordinatorModule.cs', 'src/a.cs')),
        (Test-MergeOrderedOverlap @('src/Composition/*') @('src/Composition/Web.cs')),
        (Test-MergeOrderedOverlap @('src/a.cs') @('src/b.cs')))
    Case 'ORDERED-BY-MERGE: only an exact composition-file overlap is merge-ordered' (($mo -join ',') -eq 'True,False,False,False') ($mo -join ',')
    $mb = @(
        [ordered]@{ id = 'M.T1'; state = 'ticketed'; kind = 'build'; dependsOn = @(); writeSet = @('src/Web/Routes.razor', 'src/x.cs') },
        [ordered]@{ id = 'M.T2'; state = 'planned'; kind = 'build'; dependsOn = @(); writeSet = @('src/Web/Routes.razor', 'src/y.cs') },
        [ordered]@{ id = 'M.T3'; state = 'planned'; kind = 'build'; dependsOn = @(); writeSet = @('src/y.cs') })
    $mp = @(Get-BoardProblems $mb | ForEach-Object { $_ })   # it returns , $problems (one List)
    Case 'ORDERED-BY-MERGE: the board accepts a shared Routes.razor, still refuses a shared ordinary file' ($mp.Count -eq 1 -and $mp[0] -match '^UNORDERED (M\.T2 / M\.T3|M\.T3 / M\.T2) : src/y\.cs$') ($mp -join ' | ')

    # ORDERED-BY-MERGE, builder side (kit item IN-20261018134209-b23c): a composition file shared with an unordered
    # open row takes only added lines; a removed line is refused, an append passes, and an ordered sharer allows edits.
    $cg = Join-Path $Scratch 'compedit'; New-Item -ItemType Directory -Path "$cg\src\Web" -Force | Out-Null
    git -C $cg init -q -b main; git -C $cg config user.email t@t; git -C $cg config user.name t
    Set-Content "$cg\src\Web\Program.cs" "line1`nline2"; git -C $cg add -A; git -C $cg commit -q -m base
    $ct = @(
        [ordered]@{ id = 'C.T1'; state = 'building'; dependsOn = @(); writeSet = @('src/Web/Program.cs', 'src/a.cs') },
        [ordered]@{ id = 'C.T2'; state = 'ticketed'; dependsOn = @(); writeSet = @('src\Web\Program.cs') },
        [ordered]@{ id = 'C.T3'; state = 'planned'; dependsOn = @('C.T1'); writeSet = @('src/Web/Program.cs') })
    Set-Content "$cg\src\Web\Program.cs" "line1`nline2`nline3"
    $ca = @(Get-CompositionEditRefusals $ct 'C.T1' $cg @('src/Web/Program.cs'))
    Set-Content "$cg\src\Web\Program.cs" "line1`nline2 changed"
    $cr = @(Get-CompositionEditRefusals $ct 'C.T1' $cg @('src/Web/Program.cs'))
    $ct[1].dependsOn = @('C.T1')
    $co = @(Get-CompositionEditRefusals $ct 'C.T1' $cg @('src/Web/Program.cs'))
    Case 'ORDERED-BY-MERGE: a shared composition file takes appends only, unless the sharer is ordered' ($ca.Count -eq 0 -and $cr.Count -eq 1 -and $cr[0] -match '^COMPOSITION-EDIT src/Web/Program\.cs removes or changes 1 line\(s\); shared with C\.T2 ' -and $co.Count -eq 0) ("append=$($ca -join '|') change=$($cr -join '|') ordered=$($co -join '|')")
    # A sharer already on main (integrated, like done) is in the builder's base, so it is no merge peer (kit item
    # IN-20261023051312-f824); a built sharer has not landed and still is one.
    $ct += [ordered]@{ id = 'C.T4'; state = 'integrated'; dependsOn = @(); writeSet = @('src/Web/Program.cs') }
    $ci = @(Get-CompositionEditRefusals $ct 'C.T1' $cg @('src/Web/Program.cs'))
    $ct[3].state = 'built'
    $cb = @(Get-CompositionEditRefusals $ct 'C.T1' $cg @('src/Web/Program.cs'))
    Case 'ORDERED-BY-MERGE: an integrated sharer is no merge peer, a built one still is' ($ci.Count -eq 0 -and $cb.Count -eq 1 -and $cb[0] -match 'shared with C\.T4 ') ("integrated=$($ci -join '|') built=$($cb -join '|')")

    # ORDERED-BY-MERGE, integrator side (kit item IN-20261018134210-ede5): an append that no longer applies because
    # another row appended at the same place is merged by its added lines and reverses clean; a patch that changes a
    # composition line, or that also conflicts in an ordinary file, is refused and main is left alone.
    $mg = Join-Path $Scratch 'compmerge'; New-Item -ItemType Directory -Path "$mg\src\Web" -Force | Out-Null
    git -C $mg init -q -b main; git -C $mg config user.email t@t; git -C $mg config user.name t; git -C $mg config core.autocrlf false
    $pf = "$mg\src\Web\Program.cs"; $of = "$mg\src\o.cs"
    [IO.File]::WriteAllText($pf, "s.AddA();`ns.AddB();`n}`n"); [IO.File]::WriteAllText($of, "o1`n"); git -C $mg add -A; git -C $mg commit -q -m base
    [IO.File]::WriteAllText($pf, "s.AddA();`ns.AddB();`ns.AddC();`n}`n"); git -C $mg diff --output="$mg\..\m-add.patch"
    [IO.File]::WriteAllText($pf, "s.AddA();`ns.AddB2();`n}`n"); git -C $mg diff --output="$mg\..\m-chg.patch"
    [IO.File]::WriteAllText($pf, "s.AddA();`ns.AddB();`ns.AddC();`n}`n"); [IO.File]::WriteAllText($of, "o1 mine`n"); git -C $mg diff --output="$mg\..\m-both.patch"
    git -C $mg checkout -q -- .
    [IO.File]::WriteAllText($pf, "s.AddA();`ns.AddB();`ns.AddD();`n}`n"); [IO.File]::WriteAllText($of, "o1 theirs`n")
    & git -C $mg apply --check "$mg\..\m-add.patch" 2>&1 | Out-Null; $mgRaw = $LASTEXITCODE
    $mgA = New-CompositionMergedPatch $mg "$mg\..\m-add.patch" "$mg\..\m-add.merged.patch"
    $mgApplied = ''; if ($mgA.Ok) { git -C $mg apply "$mg\..\m-add.merged.patch"; $mgApplied = [IO.File]::ReadAllText($pf); git -C $mg apply -R "$mg\..\m-add.merged.patch" }
    $mgBack = [IO.File]::ReadAllText($pf)
    $mgC = New-CompositionMergedPatch $mg "$mg\..\m-chg.patch" "$mg\..\m-chg.merged.patch"
    $mgB = New-CompositionMergedPatch $mg "$mg\..\m-both.patch" "$mg\..\m-both.merged.patch"
    Case 'ORDERED-BY-MERGE: the integrator merges an append by its added lines, refuses a change or an ordinary conflict' ($mgRaw -ne 0 -and $mgA.Ok -and $mgApplied -eq "s.AddA();`ns.AddB();`ns.AddC();`ns.AddD();`n}`n" -and $mgBack -eq "s.AddA();`ns.AddB();`ns.AddD();`n}`n" -and -not $mgC.Ok -and $mgC.Reason -match 'not add-only' -and -not $mgB.Ok -and $mgB.Reason -match 'outside the composition' -and [IO.File]::ReadAllText($of) -eq "o1 theirs`n") ("raw=$mgRaw a=$($mgA.Ok)/$($mgA.Reason) applied=$($mgApplied -replace "`n", '\n') back=$($mgBack -replace "`n", '\n') c=$($mgC.Reason) b=$($mgB.Reason)")
    # ORDERED-BY-MERGE for the id register (kit item IN-20261023221543-c537): two rows that both append allocate events
    # to docs/requirements/ids.yaml need no dependsOn order; the second lands by its added lines, unless it allocates an
    # id main already allocates (two rows numbered the same id in parallel), which is refused and main is left alone.
    $ix = Join-Path $Scratch 'idsmerge'; New-Item -ItemType Directory -Path "$ix\docs\requirements" -Force | Out-Null
    git -C $ix init -q -b main; git -C $ix config user.email t@t; git -C $ix config user.name t; git -C $ix config core.autocrlf false
    $ixf = "$ix\docs\requirements\ids.yaml"; $ixE = { param($id) "- {event: allocate, kind: REQ, id: $id, owner_artifact: F}`n" }
    [IO.File]::WriteAllText($ixf, "events:`n" + (& $ixE 'REQ-X-001')); git -C $ix add -A; git -C $ix commit -q -m base
    [IO.File]::WriteAllText($ixf, "events:`n" + (& $ixE 'REQ-X-001') + (& $ixE 'REQ-X-002')); git -C $ix diff --output="$ix\..\i-a.patch"
    [IO.File]::WriteAllText($ixf, "events:`n" + (& $ixE 'REQ-X-001') + (& $ixE 'REQ-Y-001')); git -C $ix diff --output="$ix\..\i-dup.patch"
    [IO.File]::WriteAllText($ixf, "events:`n" + (& $ixE 'REQ-X-001') + (& $ixE 'REQ-Y-001')); git -C $ix add -A; git -C $ix commit -q -m peer
    $ixA = New-CompositionMergedPatch $ix "$ix\..\i-a.patch" "$ix\..\i-a.merged.patch"
    $ixApplied = ''; if ($ixA.Ok) { git -C $ix apply "$ix\..\i-a.merged.patch"; $ixApplied = [IO.File]::ReadAllText($ixf); git -C $ix checkout -q -- . }
    $ixD = @(Get-AllocatorDuplicates $ix "$ix\..\i-dup.patch"); $ixDa = @(Get-AllocatorDuplicates $ix "$ix\..\i-a.patch")
    $ixOv = Test-MergeOrderedOverlap @('docs/requirements/ids.yaml') @('docs\requirements\ids.yaml', 'docs/requirements/x.yaml')
    $ixBp = (Get-BoardProblems @(@{ id = 'I.T1'; state = 'ticketed'; writeSet = @('docs/requirements/ids.yaml'); dependsOn = @() }, @{ id = 'I.T2'; state = 'ticketed'; writeSet = @('docs/requirements/ids.yaml'); dependsOn = @() })); $ixBp = @($ixBp | Where-Object { $_ })
    Case 'ORDERED-BY-MERGE: ids.yaml appends merge in parallel, a duplicate allocation is refused' ($ixOv -and $ixBp.Count -eq 0 -and $ixA.Ok -and $ixApplied -match 'REQ-X-002' -and $ixApplied -match 'REQ-Y-001' -and "$ixD" -eq 'REQ-Y-001' -and $ixDa.Count -eq 0 -and [IO.File]::ReadAllText($ixf) -notmatch 'REQ-X-002') ("ov=$ixOv bp=$($ixBp -join '|') a=$($ixA.Ok)/$($ixA.Reason) applied=$($ixApplied -replace "`n", '\n') d=$($ixD -join '|') da=$($ixDa -join '|')")
    # Owner ruling 2026-10-18 (kit item IN-20261019000559-20fa): the runner's status field shows local machine time.
    $lsNow = Format-LocalStamp; $lsUtc = Format-LocalStamp ([datetime]::new(2026, 1, 15, 12, 0, 0, [DateTimeKind]::Utc))
    $lsWant = [datetime]::new(2026, 1, 15, 12, 0, 0, [DateTimeKind]::Utc).ToLocalTime().ToString('yyyy-MM-dd HH:mm')
    $lsRunner = [IO.File]::ReadAllText((Join-Path $S 'Start-StreamRunner.ps1'))
    Case 'LOCAL-TIME: runner status text shows local time with the zone, stored stamps stay UTC' ($lsNow -match '^\d{4}-\d\d-\d\d \d\d:\d\d \S+$' -and $lsUtc.StartsWith("$lsWant ") -and $lsRunner.Contains('"idle since $(Format-LocalStamp)"') -and $lsRunner.Contains('"ticked $(Format-LocalStamp); next tick') -and -not $lsRunner.Contains('"idle since $(Get-Now)"') -and (Get-Now) -match 'Z$') "now=$lsNow utc=$lsUtc want=$lsWant"
    # Owner ruling 2026-10-18 (kit item IN-20261019004254-2880): a terminal finish names its local zone, as
    # Format-LocalStamp does, so a reader can tell local time from UTC.
    # The fixture forecasts read 'fin unknown', so the case checks the format and that FinText uses it.
    $fzText = Format-LocalStamp ([datetime]::new(2026, 1, 15, 12, 0, 0, [DateTimeKind]::Utc)) 'd MMM HH:mm'
    $fzSrc = [IO.File]::ReadAllText((Join-Path $S 'Get-StreamStatus.ps1'))
    Case 'LOCAL-TIME: a terminal finish carries the local zone' ($fzText -match '^\d{1,2} \S{3} \d\d:\d\d \S+$' -and $fzSrc.Contains("'fin ' + (Format-LocalStamp (") -and -not $fzSrc.Contains(".ToLocalTime().ToString('d MMM HH:mm')")) "text=$fzText"
    # STRAY-EMPTY (kit item IN-20261019112954-86bc): a 0-byte untracked file at a path the patch creates is moved
    # aside and the patch applies; a stray with content still REBASEs and stays where it is.
    $seR = Join-Path $Scratch 'serepo'; New-Item -ItemType Directory -Path $seR -Force | Out-Null
    git -C $seR init -q -b main; git -C $seR config user.email t@t; git -C $seR config user.name t; Grant-GitPolicy $seR
    foreach ($f in 'p', 'q') { Set-Content (Join-Path $seR "$f.txt") "$f base" }
    git -C $seR add -A; git -C $seR commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $seR | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $seR '.streams\graders') -Force | Out-Null
    Grader (Join-Path $seR '.streams\graders\S1.P.ps1') 'p.txt' 'DONE-P'
    Grader (Join-Path $seR '.streams\graders\S1.Q.ps1') 'q.txt' 'DONE-Q'
    $sePlan = @{
        groups = @(@{ id = 'S1'; name = 'se'; state = 'released'; scope = @{ include = @('F-SE') }; origin = 'plan' })
        tasks  = @(
            @{ id = 'S1.P'; group = 'S1'; title = 'P'; why = @('AC-P'); kind = 'code'; writeSet = @('p.txt', 'pn.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\S1.P.md'; grader = '.streams\graders\S1.P.ps1' } }
            @{ id = 'S1.Q'; group = 'S1'; title = 'Q'; why = @('AC-Q'); kind = 'code'; writeSet = @('q.txt', 'qn.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\S1.Q.md'; grader = '.streams\graders\S1.Q.ps1' } }
        ) }
    $sePf = Join-Path $Scratch 'seplan.json'; $sePlan | ConvertTo-Json -Depth 10 | Set-Content $sePf
    & "$S\Add-Tasks.ps1" -Repo $seR -Role plan -Session plan-se -File $sePf | Out-Null
    foreach ($seId in 'S1.P', 'S1.Q') {
        & "$S\Claim-Task.ps1" -Repo $seR -Role build -Session "build-$seId" -Task $seId | Out-Null
        $seWt = & "$S\New-TaskWorktree.ps1" -Repo $seR -Task $seId -Session "build-$seId" -WorktreeRoot $wtRoot | Select-Object -Last 1
        $seL = $seId.Substring(3).ToLower()
        Set-Content (Join-Path $seWt "$seL.txt") "$seL DONE-$($seId.Substring(3))"; Set-Content (Join-Path $seWt "${seL}n.txt") 'new file'
        & "$S\Export-TaskPatch.ps1" -Repo $seR -Task $seId -Worktree $seWt | Out-Null
        & "$S\Update-Task.ps1" -Repo $seR -Task $seId -Role build -Session "build-$seId" -To built -Release -Artifacts @{ patch = ".streams\patches\$seId.patch" } | Out-Null
    }
    [IO.File]::WriteAllBytes((Join-Path $seR 'pn.txt'), [byte[]]@()); Set-Content (Join-Path $seR 'qn.txt') 'not empty'
    & "$S\Enter-Integrator.ps1" -Repo $seR -Session integ-se | Out-Null
    $seI1 = @(& "$S\Integrate-Patch.ps1" -Repo $seR -Session integ-se -Task S1.P)
    $seI2 = @(& "$S\Integrate-Patch.ps1" -Repo $seR -Session integ-se -Task S1.Q)
    $seMoved = @(Get-ChildItem -Recurse -File (Join-Path $seR '.streams\stray') -Filter pn.txt -ErrorAction SilentlyContinue)
    Case 'STRAY-EMPTY: an empty untracked file at a created path is moved aside; a non-empty one still REBASEs' ($seI1[0] -eq 'STRAY-EMPTY S1.P pn.txt' -and $seI1 -contains 'INTEGRATED S1.P' -and (T $seR 'S1.P').state -eq 'integrated' -and (Get-Content -Raw (Join-Path $seR 'pn.txt')).Trim() -eq 'new file' -and $seMoved.Count -eq 1 -and $seI2[-1] -eq 'REBASE S1.Q' -and (Get-Content -Raw (Join-Path $seR 'qn.txt')).Trim() -eq 'not empty') (($seI1 -join ' | ') + ' :: ' + ($seI2 -join ' | '))
    # MOCKUP-TREE (kit item IN-20261107203530-f681): a mockup whose write set is in the tree hands off a patch that is
    # applied, graded and committed like a docs row; only a mockup delivered in place under .streams lands with no change.
    $mtR = Join-Path $Scratch 'mtrepo'; New-Item -ItemType Directory -Path $mtR -Force | Out-Null
    git -C $mtR init -q -b main; git -C $mtR config user.email t@t; git -C $mtR config user.name t; Grant-GitPolicy $mtR
    Set-Content (Join-Path $mtR 'm.txt') 'm base'
    git -C $mtR add -A; git -C $mtR commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $mtR | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $mtR '.streams\graders') -Force | Out-Null
    Grader (Join-Path $mtR '.streams\graders\M1.M.ps1') 'm.txt' 'DONE-M'
    $mtPlan = @{
        groups = @(@{ id = 'M1'; name = 'mt'; state = 'released'; scope = @{ include = @('F-MT') }; origin = 'plan' })
        tasks  = @(@{ id = 'M1.M'; group = 'M1'; title = 'M'; why = @('AC-M'); kind = 'mockup'; writeSet = @('m.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\M1.M.md'; grader = '.streams\graders\M1.M.ps1' } }) }
    $mtPf = Join-Path $Scratch 'mtplan.json'; $mtPlan | ConvertTo-Json -Depth 10 | Set-Content $mtPf
    & "$S\Add-Tasks.ps1" -Repo $mtR -Role plan -Session plan-mt -File $mtPf | Out-Null
    & "$S\Claim-Task.ps1" -Repo $mtR -Role build -Session 'build-mt' -Task 'M1.M' | Out-Null
    $mtWt = & "$S\New-TaskWorktree.ps1" -Repo $mtR -Task 'M1.M' -Session 'build-mt' -WorktreeRoot $wtRoot | Select-Object -Last 1
    Set-Content (Join-Path $mtWt 'm.txt') 'm DONE-M'
    & "$S\Export-TaskPatch.ps1" -Repo $mtR -Task 'M1.M' -Worktree $mtWt | Out-Null
    & "$S\Update-Task.ps1" -Repo $mtR -Task 'M1.M' -Role build -Session 'build-mt' -To built -Release -Artifacts @{ patch = '.streams\patches\M1.M.patch' } | Out-Null
    & "$S\Enter-Integrator.ps1" -Repo $mtR -Session integ-mt | Out-Null
    $mtI = @(& "$S\Integrate-Patch.ps1" -Repo $mtR -Session integ-mt -Task M1.M)
    $mtLog = @(git -C $mtR log --format=%s)
    Case 'MOCKUP-TREE: a mockup with a tree write set lands its patch and is committed, never no-tree-change' ($mtI -contains 'INTEGRATED M1.M' -and $mtI -notmatch '\(mockup\)' -and (Get-Content -Raw (Join-Path $mtR 'm.txt')).Trim() -eq 'm DONE-M' -and (T $mtR 'M1.M').state -eq 'integrated' -and ($mtLog -match '^M1\.M').Count -ge 1) (($mtI -join ' | ') + ' :: ' + ($mtLog -join ' / '))
    # INTENT-TO-ADD (kit item IN-20261106113700-53f1): a grader that reads the index sees the patch's new file on main,
    # and a reversed patch leaves no intent-to-add entry behind.
    $iaR = Join-Path $Scratch 'iarepo'; New-Item -ItemType Directory -Path $iaR -Force | Out-Null
    git -C $iaR init -q -b main; git -C $iaR config user.email t@t; git -C $iaR config user.name t; Grant-GitPolicy $iaR
    foreach ($f in 'p', 'q') { Set-Content (Join-Path $iaR "$f.txt") "$f base" }
    git -C $iaR add -A; git -C $iaR commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $iaR | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $iaR '.streams\graders') -Force | Out-Null
    Set-Content -Encoding utf8 (Join-Path $iaR '.streams\graders\I1.P.ps1') "param([string]`$Root)`nif (@(git -C `$Root ls-files --cached -- pn.txt).Count) { 'PASS C1'; exit 0 } else { 'FAIL C1: pn.txt not in the index'; exit 1 }"
    Set-Content -Encoding utf8 (Join-Path $iaR '.streams\graders\I1.Q.ps1') "param([string]`$Root)`n'FAIL C1: always red'; exit 1"
    $iaPlan = @{
        groups = @(@{ id = 'I1'; name = 'ia'; state = 'released'; scope = @{ include = @('F-IA') }; origin = 'plan' })
        tasks  = @(
            @{ id = 'I1.P'; group = 'I1'; title = 'P'; why = @('AC-P'); kind = 'code'; writeSet = @('p.txt', 'pn.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\I1.P.md'; grader = '.streams\graders\I1.P.ps1' } }
            @{ id = 'I1.Q'; group = 'I1'; title = 'Q'; why = @('AC-Q'); kind = 'code'; writeSet = @('q.txt', 'qn.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\I1.Q.md'; grader = '.streams\graders\I1.Q.ps1' } }
        ) }
    $iaPf = Join-Path $Scratch 'iaplan.json'; $iaPlan | ConvertTo-Json -Depth 10 | Set-Content $iaPf
    & "$S\Add-Tasks.ps1" -Repo $iaR -Role plan -Session plan-ia -File $iaPf | Out-Null
    foreach ($iaId in 'I1.P', 'I1.Q') {
        & "$S\Claim-Task.ps1" -Repo $iaR -Role build -Session "build-$iaId" -Task $iaId | Out-Null
        $iaWt = & "$S\New-TaskWorktree.ps1" -Repo $iaR -Task $iaId -Session "build-$iaId" -WorktreeRoot $wtRoot | Select-Object -Last 1
        $iaL = $iaId.Substring(3).ToLower()
        Set-Content (Join-Path $iaWt "$iaL.txt") "$iaL changed"; Set-Content (Join-Path $iaWt "${iaL}n.txt") 'new file'
        & "$S\Export-TaskPatch.ps1" -Repo $iaR -Task $iaId -Worktree $iaWt | Out-Null
        & "$S\Update-Task.ps1" -Repo $iaR -Task $iaId -Role build -Session "build-$iaId" -To built -Release -Artifacts @{ patch = ".streams\patches\$iaId.patch" } | Out-Null
    }
    & "$S\Enter-Integrator.ps1" -Repo $iaR -Session integ-ia | Out-Null
    $iaI1 = @(& "$S\Integrate-Patch.ps1" -Repo $iaR -Session integ-ia -Task I1.P)
    $iaI2 = @(& "$S\Integrate-Patch.ps1" -Repo $iaR -Session integ-ia -Task I1.Q)
    $iaHeadP = @(git -C $iaR ls-tree --name-only HEAD -- pn.txt)
    $iaIdxQ = @(git -C $iaR ls-files --cached -- qn.txt); $iaStQ = @(git -C $iaR status --porcelain -- qn.txt q.txt)
    Case 'INTENT-TO-ADD: a new file is in the index for the main grade; a reversed one leaves no index entry' ($iaI1 -contains 'INTEGRATED I1.P' -and $iaHeadP.Count -eq 1 -and @($iaI2 | Where-Object { $_ -like 'REVERSED I1.Q*' }).Count -eq 1 -and -not $iaIdxQ.Count -and -not $iaStQ.Count -and -not (Test-Path (Join-Path $iaR 'qn.txt'))) (($iaI1 -join ' | ') + ' :: ' + ($iaI2 -join ' | ') + " :: idxQ=$($iaIdxQ -join ',') st=$($iaStQ -join ',')")
    # BATCH DRAIN (kit item IN-20261106155331-d772): config drain.batchMax > 1 applies disjoint ready rows as one
    # combined patch, grades each, commits each row's own paths and pushes once; a red reverses the batch and the
    # first row drains singly; id-register and composition rows stay out; the default 1 makes no batch file.
    function New-BatchRepo([string] $name, [string[]] $files, [string[]] $red = @()) {
        $r = Join-Path $Scratch $name; New-Item -ItemType Directory -Path $r -Force | Out-Null
        git -C $r init -q -b main; git -C $r config user.email t@t; git -C $r config user.name t; Grant-GitPolicy $r
        foreach ($x in $files) { $fp = Join-Path $r $x; New-Item -ItemType Directory -Path (Split-Path $fp) -Force | Out-Null; Set-Content $fp "$x base" }
        git -C $r add -A; git -C $r commit -q -m base
        $bare = Join-Path $Scratch "$name-origin.git"; git init -q --bare $bare; git -C $r remote add origin $bare
        & "$S\Init-Streams.ps1" -Repo $r | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $r '.streams\graders') -Force | Out-Null
        $cfgPath = Join-Path $r '.streams\config.json'
        $cfg = if (Test-Path $cfgPath) { Get-Content -Raw $cfgPath | ConvertFrom-Json -AsHashtable } else { @{} }
        $cfg['drain'] = @{ batchMax = 3 }; $cfg | ConvertTo-Json -Depth 10 | Set-Content $cfgPath
        $ids = @(); $rows = @(); $n = 0
        foreach ($x in $files) {
            $n++; $id = "B1.R$n"; $ids += $id
            if ($red -contains $x) { Set-Content -Encoding utf8 (Join-Path $r ".streams\graders\$id.ps1") "param([string]`$Root)`n'FAIL C1: always red'; exit 1" }
            else { Grader (Join-Path $r ".streams\graders\$id.ps1") $x "DONE-$n" }
            $rows += @{ id = $id; group = 'B1'; title = "R$n"; why = @("AC-R$n"); kind = 'code'; writeSet = @($x); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = ".streams\tickets\$id.md"; grader = ".streams\graders\$id.ps1" } }
        }
        $pf = Join-Path $Scratch "$name-plan.json"
        @{ groups = @(@{ id = 'B1'; name = 'batch'; state = 'released'; scope = @{ include = @('F-B') }; origin = 'plan' }); tasks = $rows } | ConvertTo-Json -Depth 10 | Set-Content $pf
        & "$S\Add-Tasks.ps1" -Repo $r -Role plan -Session "plan-$name" -File $pf | Out-Null
        $n = 0
        foreach ($id in $ids) {
            $n++; $x = $files[$n - 1]
            & "$S\Claim-Task.ps1" -Repo $r -Role build -Session "build-$id" -Task $id | Out-Null
            $wt = & "$S\New-TaskWorktree.ps1" -Repo $r -Task $id -Session "build-$id" -WorktreeRoot $wtRoot | Select-Object -Last 1
            Set-Content (Join-Path $wt $x) "$x DONE-$n"
            & "$S\Export-TaskPatch.ps1" -Repo $r -Task $id -Worktree $wt | Out-Null
            & "$S\Update-Task.ps1" -Repo $r -Task $id -Role build -Session "build-$id" -To built -Release -Artifacts @{ patch = ".streams\patches\$id.patch" } | Out-Null
        }
        & "$S\Enter-Integrator.ps1" -Repo $r -Session "integ-$name" | Out-Null
        $r
    }
    $prevPushRef = $env:STREAM_PUSH_REF; $env:STREAM_PUSH_REF = 'main'
    try {
        $bt1 = New-BatchRepo 'bt1repo' @('a.txt', 'b.txt', 'c.txt')
        $bt1Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt1 -Session integ-bt1repo)
        $bt1Commits = @(git -C $bt1 log --format=%h -n 3)
        $bt1Names = @($bt1Commits | ForEach-Object { (@(git -C $bt1 show --name-only --format= $_) | Where-Object { $_ }) -join ',' })
        $bt1States = @('B1.R1', 'B1.R2', 'B1.R3' | ForEach-Object { (T $bt1 $_).state })
        Case 'BATCH: three disjoint green rows integrate and commit one by one with their own paths, one push' (@($bt1Out | Where-Object { $_ -like 'INTEGRATED B1.R*' }).Count -eq 3 -and @($bt1Out | Where-Object { $_ -like 'COMMITTED B1.R*' }).Count -eq 3 -and ($bt1Names -join '|') -eq 'c.txt|b.txt|a.txt' -and @($bt1Out | Where-Object { $_ -like 'PUSH* BATCH *' }).Count -eq 1 -and -not @($bt1Out | Where-Object { $_ -match '^PUSHED B1\.R' }).Count -and ($bt1States -join ',') -eq 'integrated,integrated,integrated') ($bt1Out -join ' | ')
        $bt2 = New-BatchRepo 'bt2repo' @('a.txt', 'b.txt', 'c.txt') @('b.txt')
        $bt2Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt2 -Session integ-bt2repo)
        $bt2States = @('B1.R1', 'B1.R2', 'B1.R3' | ForEach-Object { (T $bt2 $_).state })
        $bt2Off = ((Get-Content -Raw (Join-Path $bt2 'b.txt')).Trim() -eq 'b.txt base') -and ((Get-Content -Raw (Join-Path $bt2 'c.txt')).Trim() -eq 'c.txt base')
        Case 'BATCH: a red row reverses the batch; the first row drains singly, the others stay built' (@($bt2Out | Where-Object { $_ -like 'BATCH-RED B1.R1,B1.R2,B1.R3 (red: B1.R2)*' }).Count -eq 1 -and $bt2Out -contains 'INTEGRATED B1.R1' -and @($bt2Out | Where-Object { $_ -like 'COMMITTED B1.R1 *' }).Count -eq 1 -and ($bt2States -join ',') -eq 'integrated,built,built' -and $bt2Off -and -not @(git -C $bt2 status --porcelain -- b.txt c.txt).Count) ($bt2Out -join ' | ')
        # A row that turned a batch red joins no later batch while its patch is unchanged: the next drain grades it alone.
        $bt2Red = Get-Content -Raw (Join-Path $bt2 '.streams\suites\batch-red.json') -ErrorAction SilentlyContinue | ConvertFrom-Json -AsHashtable
        $bt2Out2 = @(& "$S\Integrate-Patch.ps1" -Repo $bt2 -Session integ-bt2repo)
        Case 'BATCH: the row that turned a batch red is recorded and drains singly next, no second BATCH-RED' ($bt2Red -and $bt2Red.ContainsKey('B1.R2') -and -not @($bt2Out2 | Where-Object { $_ -like 'BATCH-RED*' -or $_ -like 'TIMING batch-*' }).Count) (($bt2Out2 -join ' | ') + ' :: ' + ($bt2Red | ConvertTo-Json -Compress))
        # A red grader that rewrites a batch file makes git apply -R refuse: the batch is restored from its pre-batch
        # snapshot instead of throwing, so main holds none of the batch and the first row still drains singly.
        $bt9 = New-BatchRepo 'bt9repo' @('a.txt', 'b.txt', 'c.txt')
        Set-Content -Encoding utf8 (Join-Path $bt9 '.streams\graders\B1.R2.ps1') "param([string]`$Root)`nAdd-Content (Join-Path `$Root 'a.txt') 'scribble'`n'FAIL C1: red and rewrites a.txt'; exit 1"
        $bt9Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt9 -Session integ-bt9repo 2>&1 | ForEach-Object { "$_" })
        $bt9States = @('B1.R1', 'B1.R2', 'B1.R3' | ForEach-Object { (T $bt9 $_).state })
        $bt9Clean = -not @(git -C $bt9 status --porcelain -- a.txt b.txt c.txt).Count -and -not @(Get-ChildItem (Join-Path $bt9 '.streams\patches') -Directory -Filter '*.prebatch' -ErrorAction SilentlyContinue).Count
        Case 'BATCH: a reverse git refuses is restored from the pre-batch snapshot, no throw, first row drains singly' (@($bt9Out | Where-Object { $_ -like 'BATCH-UNDO * RESTORED*' }).Count -eq 1 -and @($bt9Out | Where-Object { $_ -like 'BATCH-RED B1.R1,B1.R2,B1.R3 (red: B1.R2)*' }).Count -eq 1 -and @($bt9Out | Where-Object { $_ -like 'COMMITTED B1.R1 *' }).Count -eq 1 -and ($bt9States -join ',') -eq 'integrated,built,built' -and $bt9Clean) ($bt9Out -join ' | ')
        # -Task with a comma list drains those rows as a batch and leaves the others built.
        $bt4 = New-BatchRepo 'bt4repo' @('a.txt', 'b.txt', 'c.txt')
        $bt4Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt4 -Session integ-bt4repo -Task 'B1.R1, B1.R3')
        $bt4States = @('B1.R1', 'B1.R2', 'B1.R3' | ForEach-Object { (T $bt4 $_).state })
        Case 'BATCH: -Task with a comma list batches those rows only' (@($bt4Out | Where-Object { $_ -like 'PUSH* BATCH B1.R1,B1.R3 *' }).Count -eq 1 -and ($bt4States -join ',') -eq 'integrated,built,integrated') ($bt4Out -join ' | ')
        $bt3 = New-BatchRepo 'bt3repo' @('a.txt', 'ids.yaml', 'src/Composition/Reg.cs', 'd.txt')
        $bt3Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt3 -Session integ-bt3repo)
        $bt3States = @('B1.R1', 'B1.R2', 'B1.R3', 'B1.R4' | ForEach-Object { (T $bt3 $_).state })
        Case 'BATCH: an id-register row stays out of the batch and built; a composition row joins it' (@($bt3Out | Where-Object { $_ -like 'COMMITTED B1.R*' }).Count -eq 3 -and @($bt3Out | Where-Object { $_ -like 'PUSH* BATCH B1.R1,B1.R3,B1.R4 *' }).Count -eq 1 -and ($bt3States -join ',') -eq 'integrated,built,integrated,integrated') ($bt3Out -join ' | ')
        # Two rows editing one composition file far apart batch together when the combined patch applies; the shared
        # file lands in the first commit and the second row commits only what is left (kit item IN-20261206193032-6af0).
        $bt5 = New-BatchRepo 'bt5repo' @('a.txt', 'b.txt')
        $bt5Reg = Join-Path $bt5 'src\Composition\Reg.cs'; New-Item -ItemType Directory -Path (Split-Path $bt5Reg) -Force | Out-Null
        Set-Content $bt5Reg (1..14 | ForEach-Object { "line $_" }); git -C $bt5 add -A -- src; git -C $bt5 commit -q -m reg -- src
        foreach ($k in 1, 2) {
            $id5 = "B1.R$k"; $pf5 = Join-Path $bt5 ".streams\patches\$id5.patch"
            $own5 = if ($k -eq 1) { 'a.txt' } else { 'b.txt' }
            $regLines = @(1..14 | ForEach-Object { "line $_" }); $regLines[$(if ($k -eq 1) { 1 } else { 12 })] = "line edited by $id5"
            $tmp5 = Join-Path $Scratch "bt5-wt$k"; if (Test-Path $tmp5) { Remove-Item -Recurse -Force $tmp5 }
            git -C $bt5 worktree add -q --detach $tmp5 HEAD
            Set-Content (Join-Path $tmp5 $own5) "$own5 DONE-$k"; Set-Content (Join-Path $tmp5 'src\Composition\Reg.cs') $regLines
            @(git -C $tmp5 diff --binary HEAD) | Set-Content -Encoding utf8NoBOM $pf5
            git -C $bt5 worktree remove --force $tmp5
        }
        $bt5Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt5 -Session integ-bt5repo)
        $bt5Reg2 = Get-Content $bt5Reg
        Case 'BATCH: two rows sharing a composition file batch together and both land' (@($bt5Out | Where-Object { $_ -like 'PUSH* BATCH B1.R1,B1.R2 *' }).Count -eq 1 -and ($bt5Reg2 -contains 'line edited by B1.R1') -and ($bt5Reg2 -contains 'line edited by B1.R2') -and -not @(git -C $bt5 status --porcelain -- src a.txt b.txt).Count -and (T $bt5 'B1.R2').state -eq 'integrated') ($bt5Out -join ' | ')
        # BATCH LANES (kit item IN-20261206201822-cb39): drain.batchLanes N > 1 grades the batch rows at once, lane 1 on
        # main (the last row, with the census) and the others in detached trees of main as graded; the red row named is
        # the lowest batch index, and every lane tree is removed after.
        function Set-LaneCase([string] $r, [int] $lanes, [string[]] $files, [int] $sleep) {
            $cfgPath = Join-Path $r '.streams\config.json'; $cfg = Get-Content -Raw $cfgPath | ConvertFrom-Json -AsHashtable
            $cfg['drain'] = @{ batchMax = 3; batchLanes = $lanes }; $cfg | ConvertTo-Json -Depth 10 | Set-Content $cfgPath
            $n = 0
            foreach ($x in $files) {
                $n++; $gp = Join-Path $r ".streams\graders\B1.R$n.ps1"
                if ((Get-Content -Raw $gp) -match 'always red') { continue }
                Set-Content -Encoding utf8 $gp ('param([string]$Root)' + "`nStart-Sleep $sleep`n" + '$f = Join-Path $Root ' + "'$x'`n" + 'if ((Test-Path $f) -and ((Get-Content -Raw $f) -match ' + "'DONE-$n')) { 'PASS C1'; exit 0 } else { 'FAIL C1'; exit 1 }")
            }
        }
        $bt6 = New-BatchRepo 'bt6repo' @('a.txt', 'b.txt')
        Set-LaneCase $bt6 2 @('a.txt', 'b.txt') 10
        $bt6Pre = @(git -C $bt6 worktree list --porcelain | Where-Object { $_ -like 'worktree *' }).Count
        $bt6Sw = [Diagnostics.Stopwatch]::StartNew()
        $bt6Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt6 -Session integ-bt6repo)
        $bt6Sw.Stop()
        $bt6Trees = @(git -C $bt6 worktree list --porcelain | Where-Object { $_ -like 'worktree *' }).Count
        Case 'BATCH LANES: two rows grade in two lanes at once, both commit, the lane tree is removed' (@($bt6Out | Where-Object { $_ -like 'BATCH-LANES 2 1:B1.R2 2:B1.R1*' }).Count -eq 1 -and @($bt6Out | Where-Object { $_ -like 'COMMITTED B1.R*' }).Count -eq 2 -and $bt6Sw.Elapsed.TotalSeconds -lt 18 -and $bt6Trees -eq $bt6Pre -and (T $bt6 'B1.R1').state -eq 'integrated' -and (T $bt6 'B1.R2').state -eq 'integrated') ("$([int]$bt6Sw.Elapsed.TotalSeconds) s trees $bt6Trees of $bt6Pre :: " + ($bt6Out -join ' | '))
        $bt7 = New-BatchRepo 'bt7repo' @('a.txt', 'b.txt', 'c.txt') @('b.txt')
        Set-LaneCase $bt7 3 @('a.txt', 'b.txt', 'c.txt') 1
        $bt7Pre = @(git -C $bt7 worktree list --porcelain | Where-Object { $_ -like 'worktree *' }).Count
        $bt7Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt7 -Session integ-bt7repo)
        Case 'BATCH LANES: a red row in lane 3 is named and the batch reverses' (@($bt7Out | Where-Object { $_ -like 'BATCH-LANES 3 *' }).Count -eq 1 -and @($bt7Out | Where-Object { $_ -like 'BATCH-RED B1.R1,B1.R2,B1.R3 (red: B1.R2)*' }).Count -eq 1 -and @(git -C $bt7 worktree list --porcelain | Where-Object { $_ -like 'worktree *' }).Count -eq $bt7Pre) ($bt7Out -join ' | ')
        $bt8 = New-BatchRepo 'bt8repo' @('a.txt', 'b.txt', 'c.txt') @('a.txt', 'b.txt')
        Set-LaneCase $bt8 3 @('a.txt', 'b.txt', 'c.txt') 1
        $bt8Out = @(& "$S\Integrate-Patch.ps1" -Repo $bt8 -Session integ-bt8repo)
        Case 'BATCH LANES: red rows in two lanes name the lowest batch index' (@($bt8Out | Where-Object { $_ -like 'BATCH-LANES 3 *' }).Count -eq 1 -and @($bt8Out | Where-Object { $_ -like 'BATCH-RED B1.R1,B1.R2,B1.R3 (red: B1.R1)*' }).Count -eq 1) ($bt8Out -join ' | ')
    } finally { $env:STREAM_PUSH_REF = $prevPushRef }
    Case 'BATCH: the default drain.batchMax 1 writes no batch patch' (-not @(Get-ChildItem (Join-Path $seR '.streams\patches') -Filter 'batch-*' -ErrorAction SilentlyContinue).Count -and -not @(Get-ChildItem (Join-Path $iaR '.streams\patches') -Filter 'batch-*' -ErrorAction SilentlyContinue).Count)

    # ALREADY-ON-MAIN (kit item IN-20261019062723-9b6e): a built patch main already holds is graded in place and
    # committed (uncommitted on main), or integrated with nothing to do (already in HEAD), never REBASE-looped.
    $amR = Join-Path $Scratch 'amrepo'; New-Item -ItemType Directory -Path $amR -Force | Out-Null
    git -C $amR init -q -b main; git -C $amR config user.email t@t; git -C $amR config user.name t; Grant-GitPolicy $amR
    foreach ($f in 'p', 'q') { Set-Content (Join-Path $amR "$f.txt") "$f base" }
    git -C $amR add -A; git -C $amR commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $amR | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $amR '.streams\graders') -Force | Out-Null
    Grader (Join-Path $amR '.streams\graders\A1.P.ps1') 'p.txt' 'DONE-P'
    Grader (Join-Path $amR '.streams\graders\A1.Q.ps1') 'q.txt' 'DONE-Q'
    $amPlan = @{
        groups = @(@{ id = 'A1'; name = 'am'; state = 'released'; scope = @{ include = @('F-AM') }; origin = 'plan' })
        tasks  = @(
            @{ id = 'A1.P'; group = 'A1'; title = 'P'; why = @('AC-P'); kind = 'code'; writeSet = @('p.txt', 'pn.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\A1.P.md'; grader = '.streams\graders\A1.P.ps1' } }
            @{ id = 'A1.Q'; group = 'A1'; title = 'Q'; why = @('AC-Q'); kind = 'code'; writeSet = @('q.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\A1.Q.md'; grader = '.streams\graders\A1.Q.ps1' } }
        ) }
    $amPf = Join-Path $Scratch 'amplan.json'; $amPlan | ConvertTo-Json -Depth 10 | Set-Content $amPf
    & "$S\Add-Tasks.ps1" -Repo $amR -Role plan -Session plan-am -File $amPf | Out-Null
    foreach ($amId in 'A1.P', 'A1.Q') {
        & "$S\Claim-Task.ps1" -Repo $amR -Role build -Session "build-$amId" -Task $amId | Out-Null
        $amWt = & "$S\New-TaskWorktree.ps1" -Repo $amR -Task $amId -Session "build-$amId" -WorktreeRoot $wtRoot | Select-Object -Last 1
        if ($amId -eq 'A1.P') { Set-Content (Join-Path $amWt 'p.txt') 'p DONE-P'; Set-Content (Join-Path $amWt 'pn.txt') 'new file' } else { Set-Content (Join-Path $amWt 'q.txt') 'q DONE-Q' }
        & "$S\Export-TaskPatch.ps1" -Repo $amR -Task $amId -Worktree $amWt | Out-Null
        & "$S\Update-Task.ps1" -Repo $amR -Task $amId -Role build -Session "build-$amId" -To built -Release -Artifacts @{ patch = ".streams\patches\$amId.patch" } | Out-Null
    }
    # P sits on main uncommitted (a new file too); Q is already committed on HEAD
    git -C $amR apply --binary (Join-Path $amR '.streams\patches\A1.P.patch')
    git -C $amR apply --binary (Join-Path $amR '.streams\patches\A1.Q.patch'); git -C $amR add -A -- q.txt; git -C $amR commit -q -m 'Q by hand' -- q.txt
    & "$S\Enter-Integrator.ps1" -Repo $amR -Session integ-am | Out-Null
    # a 0-byte index.lock left by a git killed mid-write (kit item IN-20261106091627-076d) is cleared before the commit
    $amLock = Join-Path $amR '.git\index.lock'; New-Item -ItemType File -Path $amLock -Force | Out-Null; (Get-Item $amLock).LastWriteTime = (Get-Date).AddMinutes(-20)
    $amI1 = @(& "$S\Integrate-Patch.ps1" -Repo $amR -Session integ-am -Task A1.P)
    $amStale = @($amI1 | Where-Object { $_ -like 'STALE-INDEX-LOCK removed *' })
    $amI1 = @($amI1 | Where-Object { $_ -notlike 'STALE-INDEX-LOCK*' })
    $amC1 = @(git -C $amR show --name-only --format='%s' HEAD) | Where-Object { $_ }
    Case 'ALREADY-ON-MAIN: a patch held uncommitted on main is graded in place and committed, not REBASEd' ($amI1[0] -eq 'ALREADY-APPLIED A1.P' -and $amI1[1] -eq 'INTEGRATED A1.P' -and $amI1[2] -like 'COMMITTED A1.P *' -and (T $amR 'A1.P').state -eq 'integrated' -and $amC1[0] -like 'A1.P:*' -and ((@($amC1 | Select-Object -Skip 1) | Sort-Object) -join ',') -eq 'p.txt,pn.txt' -and (Get-Content -Raw (Join-Path $amR 'p.txt')).Trim() -eq 'p DONE-P') (($amI1 -join ' | ') + ' :: ' + ($amC1 -join ','))
    Case 'STALE-INDEX-LOCK: an empty index.lock older than 3 min with no older git running is removed and the commit lands' ($amStale.Count -eq 1 -and -not (Test-Path $amLock) -and $amI1[2] -like 'COMMITTED A1.P *' -and (Select-String -Path (Join-Path $amR '.streams\decisions.md') -Pattern 'removed stale .*index\.lock' -Quiet)) (($amStale -join ' | ') + ' :: ' + ($amI1 -join ' | '))
    # a fresh empty lock, or an old one with content, may belong to a live git: never removed
    $silCall = ". '$S\lib\Streams.ps1'; `$P = Get-StreamPaths '$amR'; Clear-StaleGitIndexLock `$P kit-test '$amR'"
    New-Item -ItemType File -Path $amLock -Force | Out-Null
    $silFresh = @(pwsh -NoProfile -Command $silCall); $silFreshKept = Test-Path $amLock
    Set-Content $amLock 'x'; (Get-Item $amLock).LastWriteTime = (Get-Date).AddMinutes(-20)
    $silFull = @(pwsh -NoProfile -Command $silCall); $silFullKept = Test-Path $amLock; Remove-Item $amLock -Force
    Case 'STALE-INDEX-LOCK: a fresh empty lock or an old non-empty lock is left in place' (-not ($silFresh -join '') -and $silFreshKept -and -not ($silFull -join '') -and $silFullKept) "fresh=$($silFresh -join ',') kept=$silFreshKept full=$($silFull -join ',') kept=$silFullKept"
    $amHead = git -C $amR rev-parse HEAD
    $amI2 = @(& "$S\Integrate-Patch.ps1" -Repo $amR -Session integ-am -Task A1.Q)
    Case 'ALREADY-ON-MAIN: a patch already committed on HEAD is integrated with nothing applied or committed' ($amI2[0] -eq 'INTEGRATED A1.Q (already in HEAD)' -and (T $amR 'A1.Q').state -eq 'integrated' -and (git -C $amR rev-parse HEAD) -eq $amHead -and -not (git -C $amR status --porcelain -- q.txt)) ($amI2 -join ' | ')
    # UNCOMMITTED (kit item IN-20261119220147-a032): a commit that failed after integration is kept in
    # .streams\uncommitted.json, flagged by status and retried by the next drain until it lands.
    $ucFile = Join-Path $amR '.streams\uncommitted.json'
    Set-Content (Join-Path $amR 'p.txt') 'p DONE-P uncommitted'
    ConvertTo-Json -InputObject @([pscustomobject]@{ id = 'A1.P'; patch = (Join-Path $amR '.streams\patches\A1.P.patch'); at = '2026-11-19T00:00:00Z'; why = 'index.lock' }) | Set-Content $ucFile
    Set-Content $amLock 'x'
    $env:STREAM_INDEX_LOCK_RETRY_WAIT_SECONDS = '0'
    $ucI1 = @(& "$S\Integrate-Patch.ps1" -Repo $amR -Session integ-am -Task A1.Q)
    Remove-Item Env:STREAM_INDEX_LOCK_RETRY_WAIT_SECONDS
    $ucKept = Test-Path $ucFile; Remove-Item $amLock -Force
    $ucFlag = try { (@(& "$S\Get-StreamStatus.ps1" -Repo $amR -Json) -join "`n") -match 'UNCOMMITTED A1\.P' } catch { "status threw: $_" }
    $ucI2 = @(& "$S\Integrate-Patch.ps1" -Repo $amR -Session integ-am -Task A1.Q)
    $ucSubj = (git -C $amR log -1 --format=%s)
    Case 'UNCOMMITTED: a failed commit retry keeps the marker and status flags the row' (@($ucI1 | Where-Object { $_ -like 'UNCOMMITTED A1.P (commit retry failed*' }).Count -eq 1 -and $ucKept -and $ucFlag -eq $true) (($ucI1 -join ' | ') + " :: kept=$ucKept flag=$ucFlag")
    Case 'UNCOMMITTED: the next drain commits the row and clears the marker' (@($ucI2 | Where-Object { $_ -like 'COMMIT-RETRIED A1.P *' }).Count -eq 1 -and $ucSubj -like 'A1.P:*' -and -not (Test-Path $ucFile) -and -not (git -C $amR status --porcelain -- p.txt)) (($ucI2 -join ' | ') + " :: $ucSubj")
    ConvertTo-Json -InputObject @([pscustomobject]@{ id = 'A1.P'; patch = (Join-Path $amR '.streams\patches\A1.P.patch'); at = '2026-11-19T00:00:00Z'; why = 'x' }) | Set-Content $ucFile
    $ucI3 = @(& "$S\Integrate-Patch.ps1" -Repo $amR -Session integ-am -Task A1.Q)
    Case 'UNCOMMITTED: a marker whose paths hold no change is cleared with no commit' (@($ucI3 | Where-Object { $_ -like 'UNCOMMITTED-CLEARED A1.P*' }).Count -eq 1 -and -not (Test-Path $ucFile) -and (git -C $amR log -1 --format=%s) -eq $ucSubj) ($ucI3 -join ' | ')
    # an empty index.lock written just before the commit is too young to clear, so the commit fails on it; the retry
    # waits for it to turn stale, removes it and commits (kit item IN-20261127223637-cce3)
    Set-Content (Join-Path $amR 'p.txt') 'p DONE-P lock retry'
    ConvertTo-Json -InputObject @([pscustomobject]@{ id = 'A1.P'; patch = (Join-Path $amR '.streams\patches\A1.P.patch'); at = '2026-11-27T00:00:00Z'; why = 'index.lock' }) | Set-Content $ucFile
    New-Item -ItemType File -Path $amLock -Force | Out-Null
    $env:STREAM_STALE_INDEX_LOCK_SECONDS = '3'; $env:STREAM_INDEX_LOCK_RETRY_WAIT_SECONDS = '60'
    $lrI = @(& "$S\Integrate-Patch.ps1" -Repo $amR -Session integ-am -Task A1.Q)
    Remove-Item Env:STREAM_STALE_INDEX_LOCK_SECONDS, Env:STREAM_INDEX_LOCK_RETRY_WAIT_SECONDS
    $lrSubj = (git -C $amR log -1 --format=%s); $lrLock = Test-Path $amLock; if ($lrLock) { Remove-Item $amLock -Force }
    Case 'STALE-INDEX-LOCK: a commit that fails on a young empty index.lock waits, removes it once stale and commits' (@($lrI | Where-Object { $_ -like 'STALE-INDEX-LOCK removed *' }).Count -eq 1 -and @($lrI | Where-Object { $_ -like 'COMMIT-RETRIED A1.P *' }).Count -eq 1 -and -not $lrLock -and $lrSubj -like 'A1.P:*' -and -not (Test-Path $ucFile) -and (Select-String -Path (Join-Path $amR '.streams\decisions.md') -Pattern 'retrying a git step .* failed on index\.lock' -Quiet)) (($lrI -join ' | ') + " :: $lrSubj lock=$lrLock")
    $ucSubj = $lrSubj
    # a marker whose every patch path is under .streams has no pathspec left: git status/add/commit with no path would
    # take the whole dirty tree, so it is cleared with no commit and other dirty work stays uncommitted (kit item IN-20261127180741-a2d1)
    $ucOnly = Join-Path $amR '.streams\patches\A1.S.patch'
    [IO.File]::WriteAllText($ucOnly, "diff --git a/.streams/checks/s.py b/.streams/checks/s.py`nnew file mode 100644`n--- /dev/null`n+++ b/.streams/checks/s.py`n@@ -0,0 +1 @@`n+row check`n")
    Set-Content (Join-Path $amR 'p.txt') 'p dirty other work'
    ConvertTo-Json -InputObject @([pscustomobject]@{ id = 'A1.P'; patch = $ucOnly; at = '2026-11-19T00:00:00Z'; why = 'x' }) | Set-Content $ucFile
    $ucHead4 = git -C $amR rev-parse HEAD
    $ucI4 = @(& "$S\Integrate-Patch.ps1" -Repo $amR -Session integ-am -Task A1.Q)
    Case 'UNCOMMITTED: a marker whose every path is under .streams is cleared with no commit of the dirty tree' (@($ucI4 | Where-Object { $_ -like 'UNCOMMITTED-CLEARED A1.P*' }).Count -eq 1 -and (git -C $amR rev-parse HEAD) -eq $ucHead4 -and (git -C $amR status --porcelain -- p.txt)) (($ucI4 -join ' | ') + " :: head=$(git -C $amR log -1 --format=%s)")
    git -C $amR checkout -q -- p.txt
    # CO-LAND (kit item IN-20261123201145-57ec): a row with artifacts.coLandWith is applied and graded, its commit held
    # until the named row integrates; that row's commit then carries both patches' paths in ONE commit naming both.
    $clR = Join-Path $Scratch 'clrepo'; New-Item -ItemType Directory -Path $clR -Force | Out-Null
    git -C $clR init -q -b main; git -C $clR config user.email t@t; git -C $clR config user.name t; Grant-GitPolicy $clR
    foreach ($f in 'x', 'y') { Set-Content (Join-Path $clR "$f.txt") "$f base" }
    git -C $clR add -A; git -C $clR commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $clR | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $clR '.streams\graders') -Force | Out-Null
    Grader (Join-Path $clR '.streams\graders\C1.X.ps1') 'x.txt' 'DONE-X'
    Grader (Join-Path $clR '.streams\graders\C1.Y.ps1') 'y.txt' 'DONE-Y'
    $clPlan = @{
        groups = @(@{ id = 'C1'; name = 'cl'; state = 'released'; scope = @{ include = @('F-CL') }; origin = 'plan' })
        tasks  = @(
            @{ id = 'C1.X'; group = 'C1'; title = 'X'; why = @('AC-X'); kind = 'code'; writeSet = @('x.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\C1.X.md'; grader = '.streams\graders\C1.X.ps1' } }
            @{ id = 'C1.Y'; group = 'C1'; title = 'Y'; why = @('AC-Y'); kind = 'code'; writeSet = @('y.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\C1.Y.md'; grader = '.streams\graders\C1.Y.ps1' } }
        ) }
    $clPf = Join-Path $Scratch 'clplan.json'; $clPlan | ConvertTo-Json -Depth 10 | Set-Content $clPf
    & "$S\Add-Tasks.ps1" -Repo $clR -Role plan -Session plan-cl -File $clPf | Out-Null
    foreach ($clId in 'C1.X', 'C1.Y') {
        & "$S\Claim-Task.ps1" -Repo $clR -Role build -Session "build-$clId" -Task $clId | Out-Null
        $clWt = & "$S\New-TaskWorktree.ps1" -Repo $clR -Task $clId -Session "build-$clId" -WorktreeRoot $wtRoot | Select-Object -Last 1
        if ($clId -eq 'C1.X') { Set-Content (Join-Path $clWt 'x.txt') 'x DONE-X' } else { Set-Content (Join-Path $clWt 'y.txt') 'y DONE-Y' }
        & "$S\Export-TaskPatch.ps1" -Repo $clR -Task $clId -Worktree $clWt | Out-Null
        $clArt = @{ patch = ".streams\patches\$clId.patch" }; if ($clId -eq 'C1.X') { $clArt.coLandWith = 'C1.Y' }
        & "$S\Update-Task.ps1" -Repo $clR -Task $clId -Role build -Session "build-$clId" -To built -Release -Artifacts $clArt | Out-Null
    }
    & "$S\Enter-Integrator.ps1" -Repo $clR -Session integ-cl | Out-Null
    $clHead0 = git -C $clR rev-parse HEAD
    $clI1 = @(& "$S\Integrate-Patch.ps1" -Repo $clR -Session integ-cl -Task C1.X)
    $clUc = Join-Path $clR '.streams\uncommitted.json'
    $clHeldOk = ((T $clR 'C1.X').state -eq 'integrated' -and (git -C $clR rev-parse HEAD) -eq $clHead0 -and (Test-Path $clUc) -and (Get-Content -Raw $clUc) -match '"holdFor":\s*"C1\.Y"')
    Case 'CO-LAND: a coLandWith row integrates with its commit held until the partner integrates' (@($clI1 | Where-Object { $_ -like 'HELD-COMMIT C1.X *' }).Count -eq 1 -and $clHeldOk) ($clI1 -join ' | ')
    $clI2 = @(& "$S\Integrate-Patch.ps1" -Repo $clR -Session integ-cl -Task C1.Y)
    $clSubj = git -C $clR log -1 --format=%s
    $clFiles = (@(git -C $clR show --name-only --format= HEAD) | Where-Object { $_ } | Sort-Object) -join ','
    $clCount = [int](git -C $clR rev-list --count "$clHead0..HEAD")
    Case 'CO-LAND: the partner commit carries both patches in one commit naming both and clears the hold' (@($clI2 | Where-Object { $_ -like 'HELD-COMMIT C1.X *' }).Count -eq 1 -and @($clI2 | Where-Object { $_ -like 'CO-LANDED C1.X *' }).Count -eq 1 -and $clSubj -like 'C1.Y + C1.X:*' -and $clFiles -eq 'x.txt,y.txt' -and $clCount -eq 1 -and -not (Test-Path $clUc)) (($clI2 -join ' | ') + " :: $clSubj :: $clFiles :: $clCount")
    # NO-CODE-CHANGE (kit item IN-20261026203916-9d38): a row built with no code change hands off a patch with no file
    # sections (G17.T116's was its test record). It is graded on main in place: green integrates with no commit, red
    # goes back to ticketed. Before the fix both REBASEd (git apply --check refuses a patch with no diff), forever.
    $ncR = Join-Path $Scratch 'ncrepo'; New-Item -ItemType Directory -Path $ncR -Force | Out-Null
    git -C $ncR init -q -b main; git -C $ncR config user.email t@t; git -C $ncR config user.name t; Grant-GitPolicy $ncR
    Set-Content (Join-Path $ncR 'p.txt') 'p DONE-P'; Set-Content (Join-Path $ncR 'q.txt') 'q base'
    git -C $ncR add -A; git -C $ncR commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $ncR | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $ncR '.streams\graders') -Force | Out-Null
    Grader (Join-Path $ncR '.streams\graders\N1.P.ps1') 'p.txt' 'DONE-P'
    Grader (Join-Path $ncR '.streams\graders\N1.Q.ps1') 'q.txt' 'DONE-Q'
    $ncPlan = @{
        groups = @(@{ id = 'N1'; name = 'nc'; state = 'released'; scope = @{ include = @('F-NC') }; origin = 'plan' })
        tasks  = @(
            @{ id = 'N1.P'; group = 'N1'; title = 'P'; why = @('AC-P'); kind = 'code'; writeSet = @('p.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\N1.P.md'; grader = '.streams\graders\N1.P.ps1' } }
            @{ id = 'N1.Q'; group = 'N1'; title = 'Q'; why = @('AC-Q'); kind = 'code'; writeSet = @('q.txt'); dependsOn = @(); estMinutes = 10; artifacts = @{ ticket = '.streams\tickets\N1.Q.md'; grader = '.streams\graders\N1.Q.ps1' } }
        ) }
    $ncPf = Join-Path $Scratch 'ncplan.json'; $ncPlan | ConvertTo-Json -Depth 10 | Set-Content $ncPf
    & "$S\Add-Tasks.ps1" -Repo $ncR -Role plan -Session plan-nc -File $ncPf | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $ncR '.streams\verdicts') -Force | Out-Null
    foreach ($ncId in 'N1.P', 'N1.Q') {
        & "$S\Claim-Task.ps1" -Repo $ncR -Role build -Session "build-$ncId" -Task $ncId | Out-Null
        Set-Content (Join-Path $ncR ".streams\verdicts\$ncId.tests.md") "# $ncId test record`n`nNo code change; patch is empty by design."
        & "$S\Update-Task.ps1" -Repo $ncR -Task $ncId -Role build -Session "build-$ncId" -To built -Release -Artifacts @{ patch = ".streams\verdicts\$ncId.tests.md" } | Out-Null
    }
    & "$S\Enter-Integrator.ps1" -Repo $ncR -Session integ-nc | Out-Null
    $ncHead = git -C $ncR rev-parse HEAD
    $ncI1 = @(& "$S\Integrate-Patch.ps1" -Repo $ncR -Session integ-nc -Task N1.P)
    $ncI2 = @(& "$S\Integrate-Patch.ps1" -Repo $ncR -Session integ-nc -Task N1.Q)
    Case 'NO-CODE-CHANGE: a patch with no file sections is graded on main; green integrates with no commit, red bounces, never REBASE' ($ncI1[-1] -eq 'INTEGRATED N1.P (no code change)' -and (T $ncR 'N1.P').state -eq 'integrated' -and (git -C $ncR rev-parse HEAD) -eq $ncHead -and $ncI2[-1] -like 'BOUNCED N1.Q*' -and (T $ncR 'N1.Q').state -eq 'ticketed' -and -not (@($ncI1 + $ncI2) -match '^REBASE')) (($ncI1 -join ' | ') + ' :: ' + ($ncI2 -join ' | '))

    # ---- A runner whose pwsh.exe an update replaced reports the renamed image ('<hex>.rbf') as its ProcessName but
    # still runs: it must stay live, or the watchdog breaks its units' claims (kit item IN-20261023121821-8738).
    $pwOut = @(pwsh -NoProfile -Command ". '$S\lib\Streams.ps1'; @(
        (Test-PwshProcess ([pscustomobject]@{ ProcessName = '2ae27b44.rbf'; Path = 'C:\Program Files\PowerShell\7\pwsh.exe' })),
        (Test-PwshProcess ([pscustomobject]@{ ProcessName = 'pwsh'; Path = '' })),
        (Test-PwshProcess ([pscustomobject]@{ ProcessName = 'node'; Path = 'C:\Program Files\nodejs\node.exe' })),
        (Test-PwshProcess ([pscustomobject]@{ ProcessName = '2ae27b44.rbf'; Path = '' }))) -join ','")
    Case 'a runner pwsh replaced by an update (renamed .rbf image) still counts as pwsh; other processes do not' ($pwOut[-1] -eq 'True,True,False,False') ($pwOut -join ' | ')
    # ---- A nightly Tier 2 that YIELDED and never ran again goes to the owner queue once, by 07:00 local (kit item
    # IN-20261025145313-3448).
    $nyRepo = Join-Path $Scratch 'nightly-yield'
    New-Item -ItemType Directory -Path (Join-Path $nyRepo '.streams\logs'), (Join-Path $nyRepo '.streams\owner'), (Join-Path $nyRepo '.streams\suites\runs') -Force | Out-Null
    $nyLog = Join-Path $nyRepo '.streams\logs\suite-nightly.txt'
    [IO.File]::WriteAllText($nyLog, "2026-10-19T01:00:02 RUN-STARTED run-E1-1 snapshot x`n2026-10-20T01:00:02 YIELDED integrator lock held by integ-x; inbox item filed`n")
    $nyScript = Join-Path $Scratch 'nightly-yield.ps1'
    [IO.File]::WriteAllText($nyScript, @"
. '$S\lib\Streams.ps1'
`$P = Get-StreamPaths '$nyRepo'
Add-NightlyYieldNotice `$P ([datetime]'2026-10-20T06:59:00')
Add-NightlyYieldNotice `$P ([datetime]'2026-10-20T07:05:00')
Add-NightlyYieldNotice `$P ([datetime]'2026-10-20T09:00:00')
"@)
    $nyOut = @(pwsh -NoProfile -File $nyScript)
    $nyQ = Join-Path $nyRepo '.streams\owner\questions.md'
    $nyQText = if (Test-Path $nyQ) { [IO.File]::ReadAllText($nyQ) } else { '' }
    Case 'a nightly that yielded is queued for the owner at 07:00, not before, and only once' ($nyOut.Count -eq 3 -and $nyOut[0] -match 'not due' -and $nyOut[1] -eq 'NIGHTLY-YIELDED 2026-10-20 queued' -and $nyOut[2] -match 'already queued' -and ([regex]::Matches($nyQText, 'NIGHTLY-YIELDED 2026-10-20')).Count -eq 1) (($nyOut -join ' | ') + ' / ' + $nyQText)
    [IO.File]::AppendAllText($nyLog, "2026-10-21T01:00:02 YIELDED integrator lock held by integ-x; inbox item filed`n")
    $nyAt = [datetime]::SpecifyKind([datetime]'2026-10-21T01:30:00', [DateTimeKind]::Local).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    [IO.File]::WriteAllText((Join-Path $nyRepo '.streams\suites\runs\run-E1-2.json'), "{ `"id`": `"run-E1-2`", `"startedAt`": `"$nyAt`" }")
    [IO.File]::WriteAllText($nyScript, @"
. '$S\lib\Streams.ps1'
`$P = Get-StreamPaths '$nyRepo'
Add-NightlyYieldNotice `$P ([datetime]'2026-10-21T08:00:00')
[IO.File]::AppendAllText('$nyLog', "2026-10-22T01:00:02 RUN-STARTED run-E1-3 snapshot x``n")
Add-NightlyYieldNotice `$P ([datetime]'2026-10-22T08:00:00')
"@)
    $nyOut2 = @(pwsh -NoProfile -File $nyScript)
    $nyQText2 = [IO.File]::ReadAllText($nyQ)
    Case 'a yield followed by a run record, or a nightly that ran, is not queued' ($nyOut2.Count -eq 2 -and $nyOut2[0] -match 'followed by run-E1-2' -and $nyOut2[1] -eq 'last nightly did not yield' -and $nyQText2 -notmatch 'NIGHTLY-YIELDED 2026-10-21') (($nyOut2 -join ' | ') + ' / ' + $nyQText2)
    # Compress-StreamInboxes.ps1 moves closed items whole to inbox\archive and never an open, taken or recent one; it
    # rewrites under the inbox's own lock, so a send racing it is kept (kit item IN-20261123164855-93f4).
    $ciRepo = Join-Path $Scratch 'compressrepo'
    New-Item -ItemType Directory -Path $ciRepo -Force | Out-Null
    git -C $ciRepo init -q -b main; git -C $ciRepo config user.email t@t; git -C $ciRepo config user.name t
    Set-Content (Join-Path $ciRepo 'x.txt') 'x'; git -C $ciRepo add -A; git -C $ciRepo commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $ciRepo | Out-Null
    $ciInbox = Join-Path $ciRepo '.streams\inbox\stream-kit.md'
    $ciOld = (Get-Date).ToUniversalTime().AddDays(-30); $ciOldS = $ciOld.ToString('yyyy-MM-ddTHH:mm:ssZ'); $ciNow = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $ciLines = @(
        "- IN-20200101000001-aaaa | $ciOldS | t | open | request | - | old done ask | -",
        "- IN-20200101000002-bbbb | $ciOldS | t | open | bug | - | old declined ask | -",
        "- IN-20200101000003-cccc | $ciOldS | t | open | request | - | recent done ask | -",
        "- IN-20200101000004-dddd | $ciOldS | t | open | request | - | old open ask | -",
        "- IN-20200101000005-eeee | $ciOldS | t | open | request | - | old taken ask | -",
        "- IN-20200101000001-aaaa | $ciOldS | s1 | taken | -",
        "- IN-20200101000002-bbbb | $ciOldS | s1 | declined | out of scope",
        "- IN-20200101000001-aaaa | $ciOldS | s1 | done | fixed",
        "- IN-20200101000003-cccc | $ciNow | s1 | done | fixed",
        "- IN-20200101000005-eeee | $ciOldS | s1 | taken | -")
    [IO.File]::AppendAllText($ciInbox, (($ciLines -join "`n") + "`n"))
    $ciBefore = [IO.File]::ReadAllText($ciInbox)
    $ciDry = @(& "$S\Compress-StreamInboxes.ps1" -Repo $ciRepo -DryRun)
    Case 'compress dry run counts the old closed items and writes nothing' ((($ciDry -join ' | ') -match 'WOULD-COMPRESS stream-kit items 2 lines 5 ') -and [IO.File]::ReadAllText($ciInbox) -eq $ciBefore -and -not (Test-Path (Join-Path $ciRepo '.streams\inbox\archive'))) ($ciDry -join ' | ')
    $ciRun = @(& "$S\Compress-StreamInboxes.ps1" -Repo $ciRepo)
    $ciAfter = [IO.File]::ReadAllText($ciInbox)
    $ciArch = Join-Path $ciRepo ".streams\inbox\archive\stream-kit-$($ciOld.ToString('yyyy-MM')).md"
    $ciArchText = if (Test-Path $ciArch) { [IO.File]::ReadAllText($ciArch) } else { '' }
    $ciArchIds = @([regex]::Matches($ciArchText, '(?m)^- (IN-\S+) \| ') | ForEach-Object { $_.Groups[1].Value })
    Case 'compress moves only old done/declined items, every line, and keeps open, taken and recent ones' (($ciRun -join ' | ') -match 'COMPRESSED stream-kit items 2 lines 5 ' -and ($ciArchIds -join ',') -eq 'IN-20200101000001-aaaa,IN-20200101000002-bbbb,IN-20200101000001-aaaa,IN-20200101000002-bbbb,IN-20200101000001-aaaa' -and $ciAfter -notmatch 'aaaa|bbbb' -and ([regex]::Matches($ciAfter, 'cccc')).Count -eq 2 -and $ciAfter -match 'dddd' -and ([regex]::Matches($ciAfter, 'eeee')).Count -eq 2 -and $ciAfter -match '## Contract') (($ciRun -join ' | ') + ' / arch ' + ($ciArchIds -join ','))
    $ciOpen = @(& "$S\Get-InboxItems.ps1" -Repo $ciRepo -Skill stream-kit -Open)
    $ciAll = @(& "$S\Get-InboxItems.ps1" -Repo $ciRepo -Skill stream-kit -IncludeArchive -Json | ConvertFrom-Json)
    $ciA = @($ciAll | Where-Object { $_.id -eq 'IN-20200101000001-aaaa' })
    Case 'an archived item is found with -IncludeArchive, closed, and -Open is unchanged' ($ciA.Count -eq 1 -and $ciA[0].status -eq 'done' -and $ciA[0].archived -like 'stream-kit-*.md' -and (($ciOpen -join ' ') -match 'dddd') -and (($ciOpen -join ' ') -match 'eeee') -and (($ciOpen -join ' ') -notmatch 'aaaa')) (($ciOpen -join ' | ') + ' / ' + ($ciAll.id -join ','))
    $ciBulk = foreach ($k in 1..400) { $id = 'IN-20200102{0:D6}-ffff' -f $k; "- $id | $ciOldS | t | open | request | - | bulk $k | -"; "- $id | $ciOldS | s1 | done | ok" }
    [IO.File]::AppendAllText($ciInbox, (($ciBulk -join "`n") + "`n"))
    $ciSender = Join-Path $Scratch 'compress-sender.ps1'
    [IO.File]::WriteAllText($ciSender, "foreach (`$k in 1..12) { & '$S\Send-InboxItem.ps1' -Repo '$ciRepo' -To stream-kit -From racer -Kind request -Ask `"race `$k`" | Out-Null }")
    $ciProc = Start-Process pwsh -ArgumentList '-NoProfile', '-File', $ciSender -PassThru -WindowStyle Hidden
    foreach ($k in 1..3) { & "$S\Compress-StreamInboxes.ps1" -Repo $ciRepo | Out-Null }
    $ciProc.WaitForExit(120000) | Out-Null
    $ciRace = [IO.File]::ReadAllText($ciInbox)
    $ciRaced = @(1..12 | Where-Object { $ciRace -match "\| race $_ \|" })
    Case 'a send racing the compress is kept' ($ciRaced.Count -eq 12 -and $ciRace -notmatch 'bulk 1 ') "kept $($ciRaced.Count) of 12"
    # Prune-SuiteRuns.ps1 deletes only the output folder of an old, finished run whose groups are all closed, and never
    # a record or results file (kit item IN-20261126203801-9b5e).
    $prRepo = Join-Path $Scratch 'prunerepo'
    New-Item -ItemType Directory -Path $prRepo -Force | Out-Null
    git -C $prRepo init -q -b main
    & "$S\Init-Streams.ps1" -Repo $prRepo | Out-Null
    $prTasks = Join-Path $prRepo '.streams\tasks.json'
    $prDoc = Get-Content $prTasks -Raw | ConvertFrom-Json -AsHashtable
    $prDoc.groups = @(@{ id = 'P1'; state = 'closed' }, @{ id = 'P2'; state = 'closed' }, @{ id = 'P3'; state = 'released' })
    [IO.File]::WriteAllText($prTasks, ($prDoc | ConvertTo-Json -Depth 20))
    $prRd = Join-Path $prRepo '.streams\suites\runs'
    $prOld = (Get-Date).ToUniversalTime().AddDays(-10).ToString('yyyy-MM-ddTHH:mm:ssZ'); $prNew = (Get-Date).ToUniversalTime().AddDays(-1).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $prRuns = @(
        @{ id = 'run-P1-1'; group = 'P1'; groups = @('P1', 'P2'); status = 'done'; endedAt = $prOld; results = $true },
        @{ id = 'run-P1-2'; group = 'P1'; groups = @('P1', 'P3'); status = 'done'; endedAt = $prOld; results = $true },
        @{ id = 'run-P1-3'; group = 'P1'; groups = @('P1'); status = 'done'; endedAt = $prNew; results = $true },
        @{ id = 'run-P1-4'; group = 'P1'; groups = @('P1'); status = 'running'; endedAt = $null; results = $false },
        @{ id = 'run-P1-5'; group = 'P1'; groups = @('P1'); status = 'done'; endedAt = $prOld; results = $false },
        @{ id = 'retest-P2-1'; group = 'P2'; status = 'abandoned'; endedAt = $null; startedAt = $prOld; results = $false })
    foreach ($pr in $prRuns) {
        $prDir = Join-Path $prRd "$($pr.id)\Tests.Unit"; New-Item -ItemType Directory -Path $prDir -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $prDir 'x.trx'), ('x' * 2048))
        $prRec = [ordered]@{ id = $pr.id; group = $pr.group; status = $pr.status; startedAt = $(if ($pr.ContainsKey('startedAt')) { $pr['startedAt'] } else { $prOld }); endedAt = $pr.endedAt }
        if ($pr.ContainsKey('groups')) { $prRec.groups = $pr['groups'] }
        [IO.File]::WriteAllText((Join-Path $prRd "$($pr.id).json"), ($prRec | ConvertTo-Json))
        if ($pr.results) { [IO.File]::WriteAllText((Join-Path $prRd "$($pr.id).results.json"), '[]') }
    }
    New-Item -ItemType Directory -Path (Join-Path $prRd 'run-P9-1') -Force | Out-Null
    $prDry = @(& "$S\Prune-SuiteRuns.ps1" -Repo $prRepo -DryRun)
    $prLeft = @(Get-ChildItem $prRd -Directory | ForEach-Object Name)
    Case 'prune dry run names only the old closed finished runs and deletes nothing' ((($prDry -join ' | ') -match 'WOULD-PRUNE run-P1-1 ') -and (($prDry -join ' | ') -match 'WOULD-PRUNE retest-P2-1 ') -and (($prDry -join ' | ') -match 'PRUNE-DONE runs 2 ') -and (($prDry -join ' | ') -match 'ORPHAN run-P9-1') -and $prLeft.Count -eq 7) ($prDry -join ' | ')
    $prRun = @(& "$S\Prune-SuiteRuns.ps1" -Repo $prRepo)
    $prLeft = @(Get-ChildItem $prRd -Directory | ForEach-Object Name | Sort-Object)
    $prFiles = @(Get-ChildItem $prRd -File).Count
    Case 'prune deletes the folders of old finished runs of closed groups and keeps every record, results file and other folder' ((($prRun -join ' | ') -match 'PRUNE-DONE runs 2 ') -and ($prLeft -join ',') -eq 'run-P1-2,run-P1-3,run-P1-4,run-P1-5,run-P9-1' -and $prFiles -eq 9 -and (Get-Content (Join-Path $prRepo '.streams\decisions.md') -Raw) -match 'Prune-SuiteRuns: deleted 2') (($prRun -join ' | ') + ' / left ' + ($prLeft -join ',') + " files $prFiles")
    # Invoke-ImpactRetest.ps1 -Lanes 2 runs two row checks at once, the second in a worktree of HEAD plus the tracked
    # dirty diff, and writes the lines in row id order (kit item IN-20261206082715-de8b).
    $irRepo = Join-Path $Scratch 'impactlanes'
    New-Item -ItemType Directory -Path $irRepo -Force | Out-Null
    git -C $irRepo init -q -b main
    [IO.File]::WriteAllText((Join-Path $irRepo 'a.txt'), 'clean')
    git -C $irRepo add a.txt; git -C $irRepo -c user.email=t@t -c user.name=t commit -q -m init
    [IO.File]::WriteAllText((Join-Path $irRepo 'a.txt'), 'dirty')
    & "$S\Init-Streams.ps1" -Repo $irRepo | Out-Null
    $irTasks = Join-Path $irRepo '.streams\tasks.json'
    $irDoc = Get-Content $irTasks -Raw | ConvertFrom-Json -AsHashtable
    $irDoc.groups = @(@{ id = 'L1'; state = 'integrating' })
    $irDoc.tasks = @(foreach ($n in 1, 2) { @{ id = "L1.T00$n"; group = 'L1'; kind = 'code'; state = 'integrated'; title = "lane row $n"; writeSet = @("src/f$n.cs"); dependsOn = @(); history = @() } })
    [IO.File]::WriteAllText($irTasks, ($irDoc | ConvertTo-Json -Depth 20))
    New-Item -ItemType Directory -Path (Join-Path $irRepo '.streams\checks') -Force | Out-Null
    foreach ($n in 1, 2) { [IO.File]::WriteAllText((Join-Path $irRepo ".streams\checks\L1.T00$n.ps1"), "param([string] `$Root)`nStart-Sleep -Seconds 10`nif ((Get-Content -Raw (Join-Path `$Root 'a.txt')) -ne 'dirty') { 'FAIL not dirty'; exit 1 }`nexit 0") }
    $irSw = [Diagnostics.Stopwatch]::StartNew()
    $irOut = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 -Lanes 2 2>&1 | ForEach-Object { [string]$_ })
    $irSecs = $irSw.Elapsed.TotalSeconds
    $irLog = @(Get-Content (Join-Path $irRepo '.streams\logs\L1.impact.txt') -ErrorAction SilentlyContinue)
    $irBody = @($irLog | Where-Object { $_ -match '^(PASS|FAIL) ' } | ForEach-Object { ($_ -split ' ')[0..1] -join ' ' })
    $irWt = @(git -C $irRepo worktree list).Count
    Case 'impact retest -Lanes 2 runs the checks at once on HEAD plus the dirty diff, lines in id order, lane tree removed' (($irBody -join ',') -eq 'PASS L1.T001,PASS L1.T002' -and $irSecs -lt 19 -and $irWt -eq 1 -and ($irLog -join ' ') -match 'SUMMARY L1 rows 2 classes 0 pass 2 fail 0') ("$([int]$irSecs)s wt $irWt / " + ($irLog -join ' | ') + ' / ' + (($irOut | Select-Object -Last 3) -join ' | '))
    # A check naming playwright or Tests.E2E stays in lane 1: a lane tree has no ignored e2e stack env file
    # (tests\Tests.E2E\.auth\e2e-stack\compose.env), so its preflight failed there (kit item IN-20261208002501-78c2).
    $irRoots = Join-Path $Scratch 'impactlanes-roots'
    New-Item -ItemType Directory -Path $irRoots -Force | Out-Null
    foreach ($n in 1, 2) {
        $irCmt = $(if ($n -eq 2) { "# npx playwright test tests/dial/launch.spec.ts (Tests.E2E)`n" } else { '' })
        [IO.File]::WriteAllText((Join-Path $irRepo ".streams\checks\L1.T00$n.ps1"), "param([string] `$Root)`n$irCmt[IO.File]::WriteAllText('$irRoots\T00$n.txt', `$Root)`nexit 0")
    }
    $null = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 -Lanes 2 2>&1)
    $irPwRoot = (Get-Content -Raw -LiteralPath "$irRoots\T002.txt" -ErrorAction SilentlyContinue)
    $irFreeRoot = (Get-Content -Raw -LiteralPath "$irRoots\T001.txt" -ErrorAction SilentlyContinue)
    Case 'impact retest -Lanes 2 keeps a playwright / Tests.E2E check in lane 1 (the -Tree), other rows in a lane tree' ([IO.Path]::GetFullPath([string]$irPwRoot).TrimEnd('\') -eq [IO.Path]::GetFullPath($irRepo).TrimEnd('\') -and [string]$irFreeRoot -and [IO.Path]::GetFullPath([string]$irFreeRoot).TrimEnd('\') -ne [IO.Path]::GetFullPath($irRepo).TrimEnd('\')) "playwright row root '$irPwRoot' free row root '$irFreeRoot' repo '$irRepo'"
    # -Resume -Lanes 2 runs the rows left in lanes too, as a whole run does (kit item IN-20261211155755-4ebd).
    Remove-Item -LiteralPath "$irRoots\T001.txt", "$irRoots\T002.txt" -Force -ErrorAction SilentlyContinue
    [IO.File]::WriteAllText((Join-Path $irRepo '.streams\logs\L1.impact.txt'), "IMPACT-RETEST L1 head $((git -C $irRepo rev-parse HEAD).Trim()) dirty-files 1 started 2026-12-11T00:00:00Z`n")
    $irResOut = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 -Resume -Lanes 2 2>&1 | ForEach-Object { [string]$_ })
    $irResFree = (Get-Content -Raw -LiteralPath "$irRoots\T001.txt" -ErrorAction SilentlyContinue)
    $irResLog = @(Get-Content (Join-Path $irRepo '.streams\logs\L1.impact.txt') -ErrorAction SilentlyContinue)
    Case 'impact retest -Resume -Lanes 2 runs the rows left in lanes, lines in id order' ([string]$irResFree -and [IO.Path]::GetFullPath([string]$irResFree).TrimEnd('\') -ne [IO.Path]::GetFullPath($irRepo).TrimEnd('\') -and (@($irResLog | Where-Object { $_ -match '^PASS ' } | ForEach-Object { ($_ -split ' ')[1] }) -join ',') -eq 'L1.T001,L1.T002' -and ($irResLog -join ' ') -match 'SUMMARY L1 rows 2 classes 0 pass 2 fail 0' -and @(git -C $irRepo worktree list).Count -eq 1) ("free row root '$irResFree' / " + ($irResLog -join ' | ') + ' / ' + (($irResOut | Select-Object -Last 3) -join ' | '))
    # -Resume on a moved HEAD re-runs only the rows whose write set the new commits touch and keeps the other lines,
    # under a header that takes the new head (kit item IN-20261211155755-4ebd: main moved under an 11-hour retest).
    Remove-Item -LiteralPath "$irRoots\T001.txt", "$irRoots\T002.txt" -Force -ErrorAction SilentlyContinue
    $irOldHead = (git -C $irRepo rev-parse HEAD).Trim()
    [IO.File]::WriteAllText((Join-Path $irRepo '.streams\logs\L1.impact.txt'), "IMPACT-RETEST L1 head $irOldHead dirty-files 1 started 2026-12-11T00:00:00Z`nPASS L1.T001 exit 0 1s`nPASS L1.T002 exit 0 1s`nPASS class Old.Class exit 0 1s`n")
    New-Item -ItemType Directory -Path (Join-Path $irRepo 'src') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $irRepo 'src\f2.cs'), 'moved')
    git -C $irRepo add src/f2.cs; git -C $irRepo -c user.email=t@t -c user.name=t commit -q -m moved
    $irNewHead = (git -C $irRepo rev-parse HEAD).Trim()
    $irMvOut = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 -Resume 2>&1 | ForEach-Object { [string]$_ })
    $irMvLog = @(Get-Content (Join-Path $irRepo '.streams\logs\L1.impact.txt') -ErrorAction SilentlyContinue)
    $irMvOk = $irMvLog.Count -and $irMvLog[0] -eq "IMPACT-RETEST L1 head $irNewHead dirty-files 1 started 2026-12-11T00:00:00Z" -and -not (Test-Path -LiteralPath "$irRoots\T001.txt") -and (Test-Path -LiteralPath "$irRoots\T002.txt") -and ($irMvLog -contains 'PASS L1.T001 exit 0 1s') -and -not ($irMvLog -match '^PASS class Old\.Class') -and ($irMvLog -join ' ') -match 'SUMMARY L1 rows 2 classes 0 pass 2 fail 0' -and ($irMvOut -join ' ') -match 'IMPACT-MOVED L1 .* rows re-run 1: L1\.T002'
    Case 'impact retest -Resume on a moved HEAD re-runs only the rows the new commits touch and takes the new head' $irMvOk (($irMvLog -join ' | ') + ' / ' + (($irMvOut | Select-Object -Last 3) -join ' | '))
    # A failing check that keeps one line per test and deletes its trx under the temp folder still leaves the trx and
    # its whole output under .streams\logs\<G>.impact\<row>\<stamp>\; a passing row leaves nothing (kit item
    # IN-20261206130639-6689).
    [IO.File]::WriteAllText((Join-Path $irRepo '.streams\checks\L1.T001.ps1'), @'
param([string] $Root)
$results = Join-Path ([IO.Path]::GetTempPath()) ('ev-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $results -Force
[IO.File]::WriteAllText((Join-Path $results 'I1.trx'), '<TestRun><Message>threw exception: FULL-STACK-MARKER at Some.Method()</Message></TestRun>')
Start-Sleep -Milliseconds 300
'FAIL I1: threw exception:'
'detail line OUTPUT-MARKER'
"CHILD-TEMP $([IO.Path]::GetTempPath())"
Remove-Item $results -Recurse -Force
exit 1
'@)
    $evOut = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 2>&1 | ForEach-Object { [string]$_ })
    $evDir = Join-Path $irRepo '.streams\logs\L1.impact'
    $evTrx = @(Get-ChildItem -LiteralPath (Join-Path $evDir 'L1.T001') -Recurse -Filter *.trx -File -ErrorAction SilentlyContinue)
    $evOutFile = @(Get-ChildItem -LiteralPath (Join-Path $evDir 'L1.T001') -Recurse -Filter output.txt -File -ErrorAction SilentlyContinue)
    $evTrxOk = $evTrx.Count -eq 1 -and (Get-Content -Raw -LiteralPath $evTrx[0].FullName) -match 'FULL-STACK-MARKER'
    $evOutOk = $evOutFile.Count -eq 1 -and (Get-Content -Raw -LiteralPath $evOutFile[0].FullName) -match 'OUTPUT-MARKER'
    $evPassLeft = Test-Path -LiteralPath (Join-Path $evDir 'L1.T002')
    $evLine = @(Get-Content (Join-Path $irRepo '.streams\logs\L1.impact.txt') | Where-Object { $_ -like 'FAIL L1.T001 *' })
    Case 'impact retest keeps a failed check''s deleted trx and whole output per attempt, and nothing for a pass' ($evTrxOk -and $evOutOk -and -not $evPassLeft -and $evLine.Count -eq 1 -and $evLine[0] -match '^FAIL L1\.T001 exit 1 \S+ FAIL I1: threw exception:$') ("trx $($evTrx.Count) ok $evTrxOk out $evOutOk passLeft $evPassLeft / " + ($evLine -join ' | ') + ' / ' + (($evOut | Select-Object -Last 3) -join ' | '))
    # The child TMP/TEMP sits outside every repo and git work tree: a test that asserts its temp folder has no .git or
    # .sln above it must not fail only under the impact retest (kit item IN-20261206163408-a8f9).
    [IO.File]::WriteAllText((Join-Path $irRepo 'Fake.sln'), '')
    $evOut = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 2>&1 | ForEach-Object { [string]$_ })
    $evOutAll = @(Get-ChildItem -LiteralPath (Join-Path $evDir 'L1.T001') -Recurse -Filter output.txt -File -ErrorAction SilentlyContinue | ForEach-Object { Get-Content -Raw -LiteralPath $_.FullName }) -join "`n"
    $evTemp = if ($evOutAll -match 'CHILD-TEMP (\S+)') { $Matches[1].TrimEnd('\') } else { '' }
    $evInRepo = @()
    for ($d = $evTemp; $d; $d = Split-Path $d) { if ((Test-Path -LiteralPath (Join-Path $d '.git')) -or @(Get-ChildItem -LiteralPath $d -Filter *.sln -File -ErrorAction SilentlyContinue).Count) { $evInRepo += $d } }
    $evTempGone = $evTemp -and -not (Test-Path -LiteralPath $evTemp)
    Case 'impact retest gives a check a TMP/TEMP outside every repo and git work tree and removes it after' ($evTemp -and $evTemp -ne ([IO.Path]::GetTempPath().TrimEnd('\')) -and -not $evInRepo.Count -and $evTempGone) ("temp '$evTemp' repo ancestors " + ($evInRepo -join ',') + " gone $evTempGone / " + (($evOut | Select-Object -Last 3) -join ' | '))
    # The child TEMP below the scratch root names neither the row id nor a time stamp, so a test that asserts a path built
    # under TEMP holds no "T1"/"T2" tag passes under the retest too (kit item IN-20261206212949-b58a).
    $evTempRel = if ($evTemp -match '\\impact\\(.+)$') { $Matches[1] } else { '' }
    Case 'impact retest child TEMP below the scratch root holds no row id and no T<digit> time stamp' ($evTempRel -and $evTempRel -cnotmatch 'T[0-9]' -and $evTempRel -notmatch 'L1\.T00') "rel '$evTempRel' temp '$evTemp'"
    # A main-tree retest warns while an Integrate-Patch drain or a main grade holds the tree, since the checks build it
    # under a landing patch; with both locks free it prints no warning (kit item IN-20261211161931-dcae).
    $ilDrain = [IO.FileStream]::new((Join-Path $irRepo '.streams\integrate-patch.lock'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
    [IO.File]::WriteAllText((Join-Path $irRepo '.streams\main-grader.lock'), "L1.T009 main pid 1 at $((Get-Date).ToUniversalTime().AddMinutes(-3).ToString('yyyy-MM-ddTHH:mm:ssZ'))")
    try { $ilOut = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 2>&1 | ForEach-Object { [string]$_ }) } finally { $ilDrain.Dispose() }
    Remove-Item -LiteralPath (Join-Path $irRepo '.streams\main-grader.lock') -Force
    $ilFreeOut = @(& pwsh -NoProfile -File "$S\Invoke-ImpactRetest.ps1" -Repo $irRepo -Group L1 2>&1 | ForEach-Object { [string]$_ })
    $ilWarn = @($ilOut | Where-Object { $_ -like 'WARN IMPACT-LANDING *' })
    $ilLogWarn = @(Get-Content (Join-Path $irRepo '.streams\logs\L1.impact.txt') | Where-Object { $_ -like 'WARN*' })
    Case 'impact retest on the main tree warns while a drain or a main grade holds it, and not when both are free' ($ilWarn.Count -eq 2 -and ($ilWarn -join ' ') -match 'integrate-patch\.lock' -and ($ilWarn -join ' ') -match "held by 'L1\.T009 main pid 1 at \S+' for 3 min" -and -not @($ilFreeOut | Where-Object { $_ -like 'WARN IMPACT-LANDING*' }).Count -and -not $ilLogWarn.Count) (($ilWarn -join ' | ') + ' / free: ' + (($ilFreeOut | Select-Object -First 2) -join ' | '))
    Remove-Item -LiteralPath (Join-Path $irRepo 'Fake.sln') -Force    # Get-Task on a board of thousands of rows: a dependency walk calls it once per edge, so a board scan per call made
    # Get-StreamStatus take 4-7 min on 2,900 rows. The lookup must stay right after a row is replaced in place, a row is
    # added, and for a missing or duplicate id.
    $gtFile = Join-Path $Scratch 'get-task-speed.ps1'
    [IO.File]::WriteAllText($gtFile, @'
param([string] $Lib)
. $Lib
$doc = [pscustomobject]@{ tasks = [System.Collections.ArrayList]@(1..3000 | ForEach-Object { [pscustomobject]@{ id = "G1.T$_"; state = 'planned' } }) }
$sw = [Diagnostics.Stopwatch]::StartNew()
$bad = 0
foreach ($k in 1..600) { $id = "G1.T$((($k * 7) % 3000) + 1)"; if ((Get-Task $doc $id).id -ne $id) { $bad++ } }
$sw.Stop()
"SPEED $([int]$sw.Elapsed.TotalMilliseconds) BAD $bad"
$doc.tasks[10] = [pscustomobject]@{ id = 'G1.T11'; state = 'built' }
"REPLACED $((Get-Task $doc 'G1.T11').state)"
[void]$doc.tasks.Add([pscustomobject]@{ id = 'G1.T3001'; state = 'ticketed' })
"ADDED $((Get-Task $doc 'G1.T3001').state)"
try { Get-Task $doc 'G9.T1' | Out-Null; 'MISSING found' } catch { 'MISSING throws' }
[void]$doc.tasks.Add([pscustomobject]@{ id = 'G1.T5'; state = 'built' })
try { Get-Task $doc 'G1.T5' | Out-Null; 'DUP found' } catch { 'DUP throws' }
'@)
    $gtOut = @(pwsh -NoProfile -File $gtFile -Lib (Join-Path $S 'lib\Streams.ps1'))
    $gtTxt = $gtOut -join ' | '
    $gtMs = if ($gtTxt -match 'SPEED (\d+) BAD 0') { [int]$Matches[1] } else { -1 }
    Case 'Get-Task on a 3000-row board answers 600 lookups in under 5 s and stays right after a replace, an add, a missing and a duplicate id' ($gtMs -ge 0 -and $gtMs -lt 5000 -and $gtTxt -match 'REPLACED built' -and $gtTxt -match 'ADDED ticketed' -and $gtTxt -match 'MISSING throws' -and $gtTxt -match 'DUP throws') $gtTxt
    # Get-StreamStatus on the live board (2,900 rows) took 4-7 min of CPU because per-row work grew with the board.
    # The guard reads the status of the same board shape at two sizes in child processes and compares their CPU time:
    # linear work grows about 4x from 150 to 600 rows, a per-row scan of the board about 16x.
    $ssr = Join-Path $Scratch 'statscale'
    New-Item -ItemType Directory -Path $ssr -Force | Out-Null
    git -C $ssr init -q -b main; git -C $ssr config user.email t@t; git -C $ssr config user.name t; Grant-GitPolicy $ssr
    Set-Content (Join-Path $ssr 'x.txt') 'x'; git -C $ssr add -A; git -C $ssr commit -q -m base
    & "$S\Init-Streams.ps1" -Repo $ssr | Out-Null
    function Measure-StatusCpu([int] $n) {
        $states = @('planned', 'ticketed', 'built', 'integrated', 'done')
        $rows = for ($k = 1; $k -le $n; $k++) {
            $g = 'S' + (1 + ($k % 3)); $st = $states[$k % $states.Count]
            $deps = if ($k -gt 3) { @("S$(1 + (($k - 3) % 3)).T$($k - 3)") } else { @() }
            @{ id = "$g.T$k"; group = $g; title = "row $k"; why = @("AC-$k"); kind = 'code'; writeSet = @("f$k.txt"); dependsOn = @($deps)
               estMinutes = 10; state = $st; claim = $null
               artifacts = @{ ticket = ".streams\tickets\$g.T$k.md"; grader = $null; patch = $null; verdict = $null }
               history = @(@{ at = (Get-Date).AddHours(-($k % 48)).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); by = 'plan-1'; to = $st; note = 'fixture' }) }
        }
        @{ groups = @(1..3 | ForEach-Object { @{ id = "S$_"; name = "scale $_"; state = 'released'; origin = 'plan'; scope = @{ include = @("FEAT-$_") } } })
           tasks = @($rows) } | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $ssr '.streams\tasks.json') -Encoding utf8
        $out = Join-Path $Scratch "statscale-$n.json"
        $p = Start-Process pwsh -ArgumentList '-NoProfile', '-File', "$S\Get-StreamStatus.ps1", '-Repo', $ssr, '-Json' -RedirectStandardOutput $out -RedirectStandardError "$out.err" -NoNewWindow -PassThru
        $null = $p.Handle; $p.WaitForExit()
        $okJson = $false; try { $null = Get-Content -Raw $out | ConvertFrom-Json; $okJson = ($p.ExitCode -eq 0) } catch { }
        [pscustomobject]@{ cpu = $p.TotalProcessorTime.TotalSeconds; ok = $okJson }
    }
    $ssSmall = Measure-StatusCpu 150
    $ssLarge = Measure-StatusCpu 600
    $ssRatio = if ($ssSmall.cpu -gt 0) { $ssLarge.cpu / $ssSmall.cpu } else { 99 }
    Case 'Get-StreamStatus CPU grows less than 8x from a 150-row to a 600-row board (no per-row scan of the board)' ($ssSmall.ok -and $ssLarge.ok -and $ssRatio -lt 8) ("150 rows {0:N1} s, 600 rows {1:N1} s, ratio {2:N1}" -f $ssSmall.cpu, $ssLarge.cpu, $ssRatio)
    # A runner loads its script and lib once per process, so it must see a publish by hash (kit item IN-20261129031230-25f8).
    $rch = Join-Path $Scratch 'runner-code-hash'
    New-Item -ItemType Directory -Path (Join-Path $rch 'lib') -Force | Out-Null
    Copy-Item (Join-Path $S 'Start-StreamRunner.ps1') $rch; Copy-Item (Join-Path $S 'lib\*.ps1') (Join-Path $rch 'lib')
    $rchOut = @(pwsh -NoProfile -Command ". '$(Join-Path $S 'lib\Streams.ps1')'; `$a = Get-RunnerCodeHash '$rch'; `$b = Get-RunnerCodeHash '$rch'; Add-Content '$(Join-Path $rch 'lib\Inbox.ps1')' '# edit'; `$c = Get-RunnerCodeHash '$rch'; Add-Content '$(Join-Path $rch 'Start-StreamRunner.ps1')' '# edit'; `$d = Get-RunnerCodeHash '$rch'; ""SAME `$(`$a -eq `$b) LIB `$(`$a -ne `$c) RUNNER `$(`$c -ne `$d) LEN `$(`$a.Length)""" 2>&1)
    $rchTxt = $rchOut -join ' | '
    Case 'Get-RunnerCodeHash is stable for unchanged files and changes when a lib file or the runner script changes' ($rchTxt -match 'SAME True LIB True RUNNER True LEN 64') $rchTxt
    # Returns by cause (plan change B9): quality rejects apart from harness returns, per built row, and the lead time.
    & {
        . "$S\lib\Streams.ps1"
        $rrNow = [datetime]::new(2026, 12, 11, 12, 0, 0, [DateTimeKind]::Utc)
        $iso = { param($d) $rrNow.AddDays(-$d).ToString('o') }
        $rrDoc = [pscustomobject]@{ tasks = @(
            [pscustomobject]@{ id = 'R.1'; history = @(
                [pscustomobject]@{ at = (& $iso 3); to = 'ticketed' }, [pscustomobject]@{ at = (& $iso 2.9); to = 'built' },
                [pscustomobject]@{ at = (& $iso 2.8); to = 'ticketed'; cause = 'verifier-fail' }, [pscustomobject]@{ at = (& $iso 2.7); to = 'built' },
                [pscustomobject]@{ at = (& $iso 2.5); to = 'integrated' }) },
            [pscustomobject]@{ id = 'R.2'; history = @(
                [pscustomobject]@{ at = (& $iso 20); to = 'ticketed' }, [pscustomobject]@{ at = (& $iso 1); to = 'built' },
                [pscustomobject]@{ at = (& $iso 0.5); to = 'ticketed'; cause = 'stale-claim' }) },
            [pscustomobject]@{ id = 'R.3'; history = @(
                [pscustomobject]@{ at = (& $iso 25); to = 'built' }, [pscustomobject]@{ at = (& $iso 24); to = 'ticketed'; cause = 'integrator-reject' }) }) }
        $rr = Get-ReturnRates $rrDoc @(7, 30) $rrNow
        $r7 = $rr.d7; $r30 = $rr.d30
        Case 'returns: quality and harness returns per built row and median ticketed-to-integrated minutes, 7 and 30 days' ($r7.built -eq 3 -and $r7.quality -eq 1 -and $r7.harness -eq 1 -and $r7.qualityRate -eq 0.333 -and $r7.leadMedianMinutes -eq 720 -and $r7.landed -eq 1 -and $r30.built -eq 4 -and $r30.quality -eq 2 -and $r30.qualityRate -eq 0.5 -and $r30.harnessRate -eq 0.25) ($rr | ConvertTo-Json -Depth 3 -Compress)
        $rr0 = Get-ReturnRates ([pscustomobject]@{ tasks = @() }) @(7) $rrNow
        Case 'returns: an empty window reads no rate, not zero' ($null -eq $rr0.d7.qualityRate -and $null -eq $rr0.d7.leadMedianMinutes) ($rr0 | ConvertTo-Json -Compress)
        $bad = try { Resolve-TicketCause 'built' 'ticketed' 'nope'; 'no-throw' } catch { "$_" }
        Case 'returns: a cause outside the list is refused, a return with none reads other' ($bad -match 'BAD-CAUSE' -and (Resolve-TicketCause 'built' 'ticketed' '') -eq 'other' -and (Resolve-TicketCause 'planned' 'ticketed' '') -eq '') $bad
        # The cause reaches history through the one state writer, and Update-Task refuses a bad one before any write.
        $stRow = [pscustomobject]@{ id = 'R.9'; state = 'building'; history = @() }
        Set-TaskState $stRow 'ticketed' 'build' 'build-r9' 'verifier refuted' 'verifier-fail'
        $stRow2 = [pscustomobject]@{ id = 'R.10'; state = 'built'; history = @() }
        Set-TaskState $stRow2 'ticketed' 'integrate' 'int-r10' 'rebase'
        $stCause = "$($stRow.history[-1].cause)|$($stRow2.history[-1].cause)"
        Case 'returns: Set-TaskState writes the named cause on the history entry, other when a return names none' ($stCause -eq 'verifier-fail|other') $stCause
        $utOut = @(& "$S\Update-Task.ps1" -Repo $repo -Task 'R.none' -Role build -Session 'build-r9' -To ticketed -Cause 'nope' 2>&1); $utCode = $LASTEXITCODE
        Case 'returns: Update-Task refuses a cause outside the list, exit 2, before reading the board' ($utCode -eq 2 -and ($utOut -join ' ') -match 'REFUSED BAD-CAUSE') "exit $utCode out: $($utOut -join ' / ')"
    }

    # --- quality cap (plan change B3): the third quality reject parks a row; harness returns never count ---
    & {
        $qrepo = Join-Path $Scratch 'qcap'; New-Item -ItemType Directory $qrepo -Force | Out-Null
        git -C $qrepo init -q; git -C $qrepo config user.email t@t; git -C $qrepo config user.name t
        Set-Content (Join-Path $qrepo 'a.txt') 'a0'; Set-Content (Join-Path $qrepo 'b.txt') 'b0'
        git -C $qrepo add -A; git -C $qrepo commit -q -m base
        & "$S\Init-Streams.ps1" -Repo $qrepo | Out-Null
        $qplan = @{ groups = @(@{ id = 'Q1'; name = 'Q'; state = 'released'; scope = @{ include = @('FEAT-X') }; origin = 'plan' })
            tasks = @(
                @{ id = 'Q1.T1'; group = 'Q1'; title = 'h'; why = @('AC-1'); kind = 'code'; writeSet = @('a.txt'); dependsOn = @(); estMinutes = 5 }
                @{ id = 'Q1.T2'; group = 'Q1'; title = 'q'; why = @('AC-2'); kind = 'code'; writeSet = @('b.txt'); dependsOn = @(); estMinutes = 5 }) }
        $qpf = Join-Path $Scratch 'qcap-plan.json'; $qplan | ConvertTo-Json -Depth 10 | Set-Content $qpf
        & "$S\Add-Tasks.ps1" -Repo $qrepo -Role plan -Session plan-1 -File $qpf | Out-Null
        $qtf = Join-Path $qrepo '.streams\tasks.json'
        $qBuilt = { param($id) $d = Get-Content -Raw $qtf | ConvertFrom-Json -AsHashtable; ($d.tasks | Where-Object { $_.id -eq $id }).state = 'built'; $d | ConvertTo-Json -Depth 30 | Set-Content $qtf }
        $qState = { param($id) [string]((Get-Content -Raw $qtf | ConvertFrom-Json).tasks | Where-Object { $_.id -eq $id }).state }
        foreach ($c in @('base-moved', 'salvage', 'stale-claim', 'other')) { & $qBuilt 'Q1.T1'; & "$S\Update-Task.ps1" -Repo $qrepo -Task Q1.T1 -Role integrate -Session int-q -To ticketed -Cause $c -Note "harness $c" | Out-Null }
        $q1 = & $qState 'Q1.T1'
        Case 'quality cap: four harness returns leave the row ticketed' ($q1 -eq 'ticketed') $q1
        $qOut = @()
        foreach ($n in 1..3) { & $qBuilt 'Q1.T2'; $qOut = @(& "$S\Update-Task.ps1" -Repo $qrepo -Task Q1.T2 -Role integrate -Session int-q -To ticketed -Cause integrator-reject -Note "red $n") }
        $q2 = & $qState 'Q1.T2'
        Case 'quality cap: the third quality reject parks the row blocked and says so' ($q2 -eq 'blocked' -and ($qOut -join ' ') -match 'QUALITY-CAP Q1\.T2') "$q2 / $($qOut -join ' | ')"
        $qq = [IO.File]::ReadAllText((Join-Path $qrepo '.streams\owner\questions.md'))
        Case 'quality cap: one owner question names the row and carries every reject note' (([regex]::Matches($qq, 'QUALITY-CAP Q1\.T2')).Count -eq 1 -and $qq.Contains('red 1') -and $qq.Contains('red 3')) $qq
        & "$S\Revise-Task.ps1" -Repo $qrepo -Session plan-1 -Task Q1.T2 -Release ticketed -Note 'owner: try again' | Out-Null
        & $qBuilt 'Q1.T2'; & "$S\Update-Task.ps1" -Repo $qrepo -Task Q1.T2 -Role integrate -Session int-q -To ticketed -Cause integrator-reject -Note 'red 4' | Out-Null
        $q3 = & $qState 'Q1.T2'
        Case 'quality cap: a released row gets three more tries (the reject after a release stays ticketed)' ($q3 -eq 'ticketed') $q3
    }
} catch {
    "FAIL harness: $_ at $($_.InvocationInfo.PositionMessage)`n$($_.ScriptStackTrace)"; $fails++
} finally {
    if (Test-Path $repo) { foreach ($w in @(git -C $repo worktree list --porcelain | Where-Object { $_ -like 'worktree *' } | Select-Object -Skip 1)) { git -C $repo worktree remove --force ($w.Substring(9)) 2>&1 | Out-Null } }
    Remove-Item Env:\STREAM_TEMP_ROOT -ErrorAction SilentlyContinue
    Remove-Item Env:\STREAM_SCRATCH_TOP_ROOT -ErrorAction SilentlyContinue
Remove-Item Env:\STREAM_WORKTREE_ROOT -ErrorAction SilentlyContinue
Remove-Item Env:\STREAM_SCRATCH_ROOT -ErrorAction SilentlyContinue
    Remove-Item Env:\STREAM_REAP_QUIET_MINUTES -ErrorAction SilentlyContinue
    if ($null -ne $prevMachineConfig) { $env:AI_MACHINE_CONFIG = $prevMachineConfig } else { Remove-Item Env:\AI_MACHINE_CONFIG -ErrorAction SilentlyContinue }
    Remove-Item -Recurse -Force $Scratch -ErrorAction SilentlyContinue
}
"RESULT fails=$fails"
exit [int]($fails -gt 0)
