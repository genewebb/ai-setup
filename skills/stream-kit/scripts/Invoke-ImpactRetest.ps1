# The impact retest of a group (owner ruling 2026-12-02 21:30 and 21:31 EST: "to close items they only have to and
# should only need the tests that are in the code path NOT all 40000 tests"; "Retest the items impact then close the
# items"). Script only, no model tokens.
#   Invoke-ImpactRetest.ps1 -Repo <repo> -Group <G> [-Session <id>] [-Classes '<leg>:<class>', ...]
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
#   SUMMARY <G> rows <n> classes <n> pass <n> fail <n> ended <UTC ISO>
# Each line is also printed. Exit 0 when nothing failed, 1 otherwise. Never run two at once on one tree: the checks
# build the main tree.
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Group,
    [string] $Session = 'integrate',
    [string[]] $Classes = @()
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\Streams.ps1"
. "$PSScriptRoot\lib\Activation.ps1"
$Repo = (Resolve-Path $Repo).Path
$P = Get-StreamPaths $Repo
# pwsh -File hands a comma list over as one string.
$Classes = @($Classes | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$doc = Read-Tasks $P
$set = Get-GroupSet $doc $Group
$landed = @($doc.tasks | Where-Object { ([string]$_.group -eq $Group -or $set.Contains([string]$_.id)) -and $_.kind -in $script:BuildKinds -and [string]$_.state -in @('integrated', 'done') } | Sort-Object { [string]$_.id })
$head = (git -C $Repo rev-parse HEAD).Trim()
$dirtyCount = @(git -C $Repo status --porcelain --untracked-files=no).Count
$logPath = Join-Path $Repo ".streams\logs\$Group.impact.txt"
$utc = { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
function Write-ImpactLine([string] $Text) { Add-Content -LiteralPath $logPath -Value $Text; [Console]::WriteLine($Text) }
Set-Content -LiteralPath $logPath -Value "IMPACT-RETEST $Group head $head dirty-files $dirtyCount started $(& $utc)"
[Console]::WriteLine("IMPACT-RETEST $Group head $head rows $($landed.Count) classes $($Classes.Count)")
$passCount = 0; $failCount = 0; $rowCount = 0
foreach ($row in $landed) {
    $checkPath = Join-Path $Repo ".streams\checks\$($row.id).ps1"
    if (-not (Test-Path -LiteralPath $checkPath)) { Write-ImpactLine "NO-CHECK $($row.id)"; continue }
    $rowCount++
    $t0 = Get-Date
    $out = & pwsh -NoProfile -File $checkPath -Root $Repo 2>&1 | Out-String
    $code = $LASTEXITCODE
    $bad = @($out -split "`n" | Where-Object { $_ -match '^(FAIL|BUILD)' } | ForEach-Object { $_.Trim() })
    if ($code -eq 0) { $passCount++ } else { $failCount++ }
    Write-ImpactLine ('{0} {1} exit {2} {3:N0}s {4}' -f $(if ($code -eq 0) { 'PASS' } else { 'FAIL' }), $row.id, $code, ((Get-Date) - $t0).TotalSeconds, ($bad -join ' | ')).TrimEnd()
}
foreach ($spec in $Classes) {
    $leg, $cls = $spec -split ':', 2
    $proj = Join-Path $Repo "tests\$leg\$leg.csproj"
    $resDir = Join-Path ([IO.Path]::GetTempPath()) ('impact-' + [guid]::NewGuid().ToString('N'))
    $t0 = Get-Date
    $null = & dotnet test $proj --nologo -p:NuGetAudit=false --filter "FullyQualifiedName~.$cls." --logger 'trx;LogFileName=impact.trx' --results-directory $resDir 2>&1
    $code = $LASTEXITCODE
    $trx = Join-Path $resDir 'impact.trx'
    $passed = 0; $failed = 0
    if (Test-Path -LiteralPath $trx) { [xml]$x = Get-Content -Raw -LiteralPath $trx; $passed = [int]$x.TestRun.ResultSummary.Counters.passed; $failed = [int]$x.TestRun.ResultSummary.Counters.failed }
    $ok = ($code -eq 0 -and $failed -eq 0 -and $passed -gt 0)
    if ($ok) { $passCount++ } else { $failCount++ }
    Write-ImpactLine ('{0} class {1}:{2} exit {3} {4:N0}s passed {5} failed {6}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $leg, $cls, $code, ((Get-Date) - $t0).TotalSeconds, $passed, $failed)
    Remove-Item -LiteralPath $resDir -Recurse -Force -ErrorAction SilentlyContinue
}
Write-ImpactLine "SUMMARY $Group rows $rowCount classes $($Classes.Count) pass $passCount fail $failCount ended $(& $utc)"
Add-Decision $P $Session "IMPACT-RETEST $Group head ${head}: $rowCount row check(s), $($Classes.Count) class(es), pass $passCount fail $failCount (owner ruling 2026-12-02 21:30 EST, code-path tests close a group)"
if ($failCount) { exit 1 }
exit 0
