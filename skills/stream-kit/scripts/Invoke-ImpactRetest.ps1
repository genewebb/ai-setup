# The impact retest of a group (owner ruling 2026-12-02 21:30 and 21:31 EST: "to close items they only have to and
# should only need the tests that are in the code path NOT all 40000 tests"; "Retest the items impact then close the
# items"). Script only, no model tokens.
#   Invoke-ImpactRetest.ps1 -Repo <repo> -Group <G> [-Session <id>] [-Classes '<leg>:<class>', ...] [-Tree <worktree>]
# Runs, one after another on the main tree (-Root <repo>), the runnable check (.streams\checks\<id>.ps1) of every
# landed (integrated or done) code/docs/mockup row of the group set, fix rows included. A check holds the row's clause
# tests and its impact entries (the existing tests that read or compose what the row changed), so together they are
# the group's code path. -Classes adds whole test classes by leg, for example the evidence classes the group's
# integration grader lists: '<leg>:<class>' runs `dotnet test tests/<leg>/<leg>.csproj --filter
# FullyQualifiedName~.<class>.` (Tests.Browser needs its browsers installed, as the suite leg does).
# Writes .streams\logs\<G>.impact.txt, read by Test-GroupClose.ps1 -Impact:
#   IMPACT-RETEST <G> head <sha> dirty-files <n> started <UTC ISO>
#   PASS|FAIL <row id> exit <n> <s>s <FAIL/BUILD lines of the check>
#   PASS|FAIL class <leg>:<class> exit <n> <s>s passed <n> failed <n>
#   NO-CHECK <row id>              (a landed row with no check file: nothing of its own to run)
# A retired row is skipped: retiring withdraws it before it lands, so a check file it left behind tests nothing.
#   VALID <row id> exit 0 <s>s <n> requirement file(s) validate with no ERROR   (-ValidateDocs, documents-only row)
#   ACCEPTED <row id> exit 0 <s>s ... failing review gates accepted in <files>   (-AcceptGateFindings, see below)
#   SUMMARY <G> rows <n> classes <n> pass <n> fail <n> ended <UTC ISO>
# Each line is also printed. Exit 0 when nothing failed, 1 otherwise. Never run two at once on one tree: the checks
# build the main tree.
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Group,
    [string] $Session = 'integrate',
    [string[]] $Classes = @(),
    # Re-runs only the FAIL lines of the existing <G>.impact.txt (after a fix), in place, and rewrites its SUMMARY.
    # Refused (exit 2) when main's HEAD is no longer the header's head: a moved tree needs a whole new retest.
    [switch] $Retry,
    # Continues a retest that stopped before its SUMMARY (a killed session): runs only the landed rows and -Classes
    # with no line yet, then writes the SUMMARY over every line. Same HEAD rule as -Retry. FAIL lines stay; follow
    # with -Retry for those.
    [switch] $Resume,
    # The tree the checks and classes build and run in (a detached worktree of main), when main is busy with the
    # integrator; tasks, checks and the log stay under -Repo's .streams. Its HEAD and dirty count head the log.
    [string] $Tree = '',
    # Owner ruling 2026-12-04 10:57 EST ("go scoped", G31): a documents-only row (every write-set path outside .streams/
    # under docs/ or src/Web/Documentation/, or none at all) is not re-run; it gets a VALID line when `reqtools validate docs/requirements`
    # in the tree prints no ERROR for any requirement file in its write set, else a FAIL line naming those files. Its old
    # check pinned revisions later rows were meant to move. Help pages are judged by the test classes given in -Classes.
    [switch] $ValidateDocs,
    # Owner answer 2026-12-04 12:53 EST (G31.T088, option A): a requirement file whose only validate ERROR is "every review
    # of the current revision has a failing gate" ends passed-with-findings; its row gets an ACCEPTED line, kept apart from
    # VALID, that names those files. Any other ERROR line still fails the row. Needs -ValidateDocs.
    [switch] $AcceptGateFindings
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\Streams.ps1"
. "$PSScriptRoot\lib\Activation.ps1"
$Repo = (Resolve-Path $Repo).Path
$P = Get-StreamPaths $Repo
$Tree = if ($Tree) { (Resolve-Path $Tree).Path } else { $Repo }
# pwsh -File hands a comma list over as one string.
$Classes = @($Classes | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$doc = Read-Tasks $P
$set = Get-GroupSet $doc $Group
$landed = @($doc.tasks | Where-Object { ([string]$_.group -eq $Group -or $set.Contains([string]$_.id)) -and $_.kind -in $script:BuildKinds -and [string]$_.state -in @('integrated', 'done') -and -not (Test-Retired $_) } | Sort-Object { [string]$_.id })
$retiredIds = [Collections.Generic.HashSet[string]]::new([string[]]@($doc.tasks | Where-Object { Test-Retired $_ } | ForEach-Object { [string]$_.id }))
$head = (git -C $Tree rev-parse HEAD).Trim()
$dirtyCount = @(git -C $Tree status --porcelain --untracked-files=no).Count
$logPath = Join-Path $Repo ".streams\logs\$Group.impact.txt"
$utc = { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
function Write-ImpactLine([string] $Text) { Add-Content -LiteralPath $logPath -Value $Text; [Console]::WriteLine($Text) }
function Invoke-RowCheck([string] $Id) {
    $checkPath = Join-Path $Repo ".streams\checks\$Id.ps1"
    $t0 = Get-Date
    # A check reads STREAM_TASK to scope itself to its row; a value another grade left in this process names the wrong row,
    # and a since time from that row does not apply to this one.
    $prevStreamTask = $env:STREAM_TASK; $prevStreamSince = $env:STREAM_SINCE_UTC
    $env:STREAM_TASK = $Id; $env:STREAM_SINCE_UTC = $null
    try {
        $out = & pwsh -NoProfile -File $checkPath -Root $Tree 2>&1 | Out-String
        $code = $LASTEXITCODE
    } finally { $env:STREAM_TASK = $prevStreamTask; $env:STREAM_SINCE_UTC = $prevStreamSince }
    $bad = @($out -split "`n" | Where-Object { $_ -match '^(FAIL|BUILD)' } | ForEach-Object { $_.Trim() })
    ('{0} {1} exit {2} {3:N0}s {4}' -f $(if ($code -eq 0) { 'PASS' } else { 'FAIL' }), $Id, $code, ((Get-Date) - $t0).TotalSeconds, ($bad -join ' | ')).TrimEnd()
}
$script:docRows = @{}
$script:validateErrors = $null
if ($AcceptGateFindings -and -not $ValidateDocs) { 'REFUSED -AcceptGateFindings needs -ValidateDocs'; exit 2 }
if ($ValidateDocs) {
    foreach ($row in $landed) {
        $paths = @($row.writeSet | ForEach-Object { [string]$_ } | Where-Object { $_ -notmatch '^\.streams/' })
        # A row that writes only .streams/ planning records changes no product file either.
        if (@($row.writeSet).Count -and -not @($paths | Where-Object { $_ -notmatch '^(docs/|src/Web/Documentation/)' }).Count) { $script:docRows[[string]$row.id] = $paths }
    }
}
function Get-ValidateErrorFiles {
    if ($null -ne $script:validateErrors) { return $script:validateErrors }
    $set = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $script:gateOnly = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $out = @(& python (Join-Path $Tree 'tools\requirements\reqtools.py') validate (Join-Path $Tree 'docs\requirements') 2>&1 | ForEach-Object { [string]$_ })
    if (-not @($out | Where-Object { $_ -match '\d+ error\(s\)' }).Count) { throw "reqtools validate printed no error count: $(($out | Select-Object -Last 3) -join ' | ')" }
    foreach ($l in $out) {
        if ($l -notmatch '^ERROR (\S+?\.yaml):') { continue }
        $file = $Matches[1]
        if ($AcceptGateFindings -and $l -match 'every review of the current revision has a failing gate') { $null = $script:gateOnly.Add($file) } else { $null = $set.Add($file) }
    }
    # A file with any other ERROR is a plain failure, whatever its gate lines say.
    $script:gateOnly.ExceptWith($set)
    $script:validateErrors = $set
    $set
}
function Invoke-RowOrValidate([string] $Id) {
    if (-not $script:docRows.ContainsKey($Id)) { return Invoke-RowCheck $Id }
    $t0 = Get-Date
    $errs = Get-ValidateErrorFiles
    $yaml = @($script:docRows[$Id] | Where-Object { $_ -match '^docs/requirements/.+\.yaml$' -and $_ -notmatch '/ids\.yaml$' })
    $bad = @($yaml | Where-Object { $errs.Contains((Split-Path $_ -Leaf)) })
    $s = ((Get-Date) - $t0).TotalSeconds
    if ($bad.Count) { return ('FAIL {0} exit 1 {1:N0}s validate ERROR in {2}' -f $Id, $s, (($bad | ForEach-Object { Split-Path $_ -Leaf }) -join ', ')) }
    if (-not $script:docRows[$Id].Count) { return 'VALID {0} exit 0 {1:N0}s writes only .streams/ planning records, no product file' -f $Id, $s }
    $accepted = @($yaml | Where-Object { $script:gateOnly.Contains((Split-Path $_ -Leaf)) } | ForEach-Object { Split-Path $_ -Leaf })
    if ($accepted.Count) { return ('ACCEPTED {0} exit 0 {1:N0}s {2} requirement file(s), no other ERROR; failing review gates accepted (owner 2026-12-04 12:53 EST) in {3}' -f $Id, $s, $yaml.Count, ($accepted -join ', ')) }
    'VALID {0} exit 0 {1:N0}s {2} requirement file(s) validate with no ERROR' -f $Id, $s, $yaml.Count
}
function Invoke-ClassCheck([string] $Spec) {
    $leg, $cls = $Spec -split ':', 2
    $proj = Join-Path $Tree "tests\$leg\$leg.csproj"
    $resDir = Join-Path ([IO.Path]::GetTempPath()) ('impact-' + [guid]::NewGuid().ToString('N'))
    $t0 = Get-Date
    $null = & dotnet test $proj --nologo -p:NuGetAudit=false --filter "FullyQualifiedName~.$cls." --logger 'trx;LogFileName=impact.trx' --results-directory $resDir 2>&1
    $code = $LASTEXITCODE
    $trx = Join-Path $resDir 'impact.trx'
    $passed = 0; $failed = 0
    if (Test-Path -LiteralPath $trx) { [xml]$x = Get-Content -Raw -LiteralPath $trx; $passed = [int]$x.TestRun.ResultSummary.Counters.passed; $failed = [int]$x.TestRun.ResultSummary.Counters.failed }
    Remove-Item -LiteralPath $resDir -Recurse -Force -ErrorAction SilentlyContinue
    $ok = ($code -eq 0 -and $failed -eq 0 -and $passed -gt 0)
    '{0} class {1}:{2} exit {3} {4:N0}s passed {5} failed {6}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $leg, $cls, $code, ((Get-Date) - $t0).TotalSeconds, $passed, $failed
}
if ($Resume) {
    if (-not (Test-Path -LiteralPath $logPath)) { "REFUSED no $Group.impact.txt to resume"; exit 2 }
    $lines = @(Get-Content -LiteralPath $logPath)
    if ($lines[0] -notmatch "^IMPACT-RETEST $([regex]::Escape($Group)) head (\S+) ") { "REFUSED $Group.impact.txt has no header"; exit 2 }
    if ($Matches[1] -ne $head) { "REFUSED main moved from $($Matches[1]) to ${head}: run a whole new impact retest"; exit 2 }
    $lines = @($lines | Where-Object { $_ -notlike 'SUMMARY *' })
    Set-Content -LiteralPath $logPath -Value $lines
    $seen = [Collections.Generic.HashSet[string]]::new()
    foreach ($l in $lines) {
        if ($l -match '^(?:PASS|FAIL) class (\S+) ') { $null = $seen.Add("class $($Matches[1])") }
        elseif ($l -match '^(?:PASS|FAIL|VALID|ACCEPTED|NO-CHECK) (\S+)') { $null = $seen.Add($Matches[1]) }
    }
    $todo = @($landed | Where-Object { -not $seen.Contains([string]$_.id) })
    [Console]::WriteLine("IMPACT-RESUME $Group head $head rows left $($todo.Count) of $($landed.Count)")
    foreach ($row in $todo) {
        if (-not $script:docRows.ContainsKey([string]$row.id) -and -not (Test-Path -LiteralPath (Join-Path $Repo ".streams\checks\$($row.id).ps1"))) { Write-ImpactLine "NO-CHECK $($row.id)"; continue }
        Write-ImpactLine (Invoke-RowOrValidate ([string]$row.id))
    }
    foreach ($spec in $Classes) { if (-not $seen.Contains("class $spec")) { Write-ImpactLine (Invoke-ClassCheck $spec) } }
    $lines = @(Get-Content -LiteralPath $logPath)
    $rowCount = @($lines | Where-Object { $_ -match '^(PASS|FAIL|VALID|ACCEPTED) (?!class )\S+ exit ' }).Count
    $classCount = @($lines | Where-Object { $_ -match '^(PASS|FAIL) class ' }).Count
    $passCount = @($lines | Where-Object { $_ -like 'PASS *' -or $_ -like 'VALID *' -or $_ -like 'ACCEPTED *' }).Count
    $failCount = @($lines | Where-Object { $_ -like 'FAIL *' }).Count
    Write-ImpactLine "SUMMARY $Group rows $rowCount classes $classCount pass $passCount fail $failCount ended $(& $utc)"
    Add-Decision $P $Session "IMPACT-RETEST $Group resumed at head ${head}: pass $passCount fail $failCount"
    if ($failCount) { exit 1 }
    exit 0
}
if ($Retry) {
    if (-not (Test-Path -LiteralPath $logPath)) { "REFUSED no $Group.impact.txt to retry"; exit 2 }
    $lines = @(Get-Content -LiteralPath $logPath)
    if ($lines[0] -notmatch "^IMPACT-RETEST $([regex]::Escape($Group)) head (\S+) ") { "REFUSED $Group.impact.txt has no header"; exit 2 }
    if ($Matches[1] -ne $head) { "REFUSED main moved from $($Matches[1]) to ${head}: run a whole new impact retest"; exit 2 }
    $lines = @($lines | Where-Object { $_ -notlike 'SUMMARY *' })
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^FAIL class (\S+) ') { $lines[$i] = (Invoke-ClassCheck $Matches[1]) + ' (retry)'; [Console]::WriteLine($lines[$i]) }
        elseif ($lines[$i] -match '^FAIL (\S+) exit ' -and $retiredIds.Contains($Matches[1])) { $lines[$i] = "RETIRED $($Matches[1]) skipped: the row was retired and never landed"; [Console]::WriteLine($lines[$i]) }
        elseif ($lines[$i] -match '^FAIL (\S+) exit ') { $lines[$i] = (Invoke-RowOrValidate $Matches[1]) + ' (retry)'; [Console]::WriteLine($lines[$i]) }
    }
    $rowCount = @($lines | Where-Object { $_ -match '^(PASS|FAIL|VALID|ACCEPTED) (?!class )\S+ exit ' }).Count
    $classCount = @($lines | Where-Object { $_ -match '^(PASS|FAIL) class ' }).Count
    $passCount = @($lines | Where-Object { $_ -like 'PASS *' -or $_ -like 'VALID *' -or $_ -like 'ACCEPTED *' }).Count
    $failCount = @($lines | Where-Object { $_ -like 'FAIL *' }).Count
    $sum = "SUMMARY $Group rows $rowCount classes $classCount pass $passCount fail $failCount ended $(& $utc)"
    Set-Content -LiteralPath $logPath -Value (@($lines) + $sum)
    [Console]::WriteLine($sum)
    Add-Decision $P $Session "IMPACT-RETEST $Group retry at head ${head}: pass $passCount fail $failCount"
    if ($failCount) { exit 1 }
    exit 0
}
Set-Content -LiteralPath $logPath -Value "IMPACT-RETEST $Group head $head dirty-files $dirtyCount started $(& $utc)"
[Console]::WriteLine("IMPACT-RETEST $Group head $head rows $($landed.Count) classes $($Classes.Count)")
$passCount = 0; $failCount = 0; $rowCount = 0
foreach ($row in $landed) {
    if (-not $script:docRows.ContainsKey([string]$row.id) -and -not (Test-Path -LiteralPath (Join-Path $Repo ".streams\checks\$($row.id).ps1"))) { Write-ImpactLine "NO-CHECK $($row.id)"; continue }
    $rowCount++
    $line = Invoke-RowOrValidate ([string]$row.id)
    if ($line -like 'PASS *' -or $line -like 'VALID *' -or $line -like 'ACCEPTED *') { $passCount++ } else { $failCount++ }
    Write-ImpactLine $line
}
foreach ($spec in $Classes) {
    $line = Invoke-ClassCheck $spec
    if ($line -like 'PASS *') { $passCount++ } else { $failCount++ }
    Write-ImpactLine $line
}
Write-ImpactLine "SUMMARY $Group rows $rowCount classes $($Classes.Count) pass $passCount fail $failCount ended $(& $utc)"
Add-Decision $P $Session "IMPACT-RETEST $Group head ${head}: $rowCount row check(s), $($Classes.Count) class(es), pass $passCount fail $failCount (owner ruling 2026-12-02 21:30 EST, code-path tests close a group)"
if ($failCount) { exit 1 }
exit 0