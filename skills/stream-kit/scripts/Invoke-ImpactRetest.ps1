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
    # Refused (exit 2) when main's HEAD is no longer the header's head: -Resume first brings the log to the new head.
    [switch] $Retry,
    # Continues a retest that stopped before its SUMMARY (a killed session): runs only the landed rows and -Classes
    # with no line yet, then writes the SUMMARY over every line. On a moved HEAD it re-runs the rows whose write set the
    # new commits touch, and every class, and keeps the other lines (it refuses only when git cannot diff the heads). FAIL lines stay; follow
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
    [switch] $AcceptGateFindings,
    # Runs the row checks in N lanes at once (kit item IN-20261206082715-de8b): lane 1 is -Tree, each other lane a detached
    # worktree of -Tree's HEAD plus its tracked dirty diff under {WorktreesRoot}\<repo>-scratch, built cold once and
    # removed at the end. A check naming docker, bash, Tests.Browser, Tests.E2E, playwright or Perf, and every documents-only row, stays in
    # lane 1, one after another: a lane tree lacks the ignored e2e stack env (tests\Tests.E2E\.auth\e2e-stack). The log lines are written in row id order, the same lines one lane writes. -Resume
    # runs the rows it has left in lanes the same way; -Retry always runs in one lane. Default 1, because each lane is a
    # cold build of the whole tree; on a host with free cores give the integrator -Lanes [Math]::Min(4, [Math]::Floor(cores / 4)),
    # at least 1 (each check build takes about 4 cores), and only when the host runs no suite leg.
    [ValidateRange(1, 8)] [int] $Lanes = 1,
    # Lane child only: the row ids this lane runs, and the file its result lines go to (no header, summary or decision).
    [string[]] $Only = @(),
    [string] $LaneOut = ''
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
# A main-tree retest builds the tree an integrator landing changes under it: Integrate-Patch applies a patch, grades it
# and may reverse it while a check compiles. Warn, never refuse: the integrator may choose to run beside its own drain.
function Test-FileHeldOpen([string] $Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    try { $fs = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None); $fs.Dispose(); $false } catch [IO.IOException] { $true } catch { $false }
}
if ($Tree -eq $Repo -and -not $LaneOut) {
    if (Test-FileHeldOpen (Join-Path $P.Root 'integrate-patch.lock')) { [Console]::WriteLine("WARN IMPACT-LANDING an Integrate-Patch drain holds $($P.Root)\integrate-patch.lock: the checks build the main tree under a landing patch; pass -Tree <worktree of main> or retry after the drain") }
    $mainLock = Get-MainTreeLockState $P
    if ($mainLock) { [Console]::WriteLine("WARN IMPACT-LANDING main-grader.lock held by '$($mainLock.holder)' for $($mainLock.minutes) min: the checks build the main tree under that grade; pass -Tree <worktree of main> or retry after it") }
}
function Write-ImpactLine([string] $Text) { Add-Content -LiteralPath $logPath -Value $Text; [Console]::WriteLine($Text) }
# Failure evidence (kit item IN-20261206130639-6689): a check keeps one line per failed test and deletes its trx, so a
# failure that does not reproduce cannot be diagnosed. Each attempt gets .streams\logs\<G>.impact\<row>\<utc stamp>\
# holding the check's whole output and a hard link (a copy across volumes) to every trx written under the child's
# TMP/TEMP, taken the moment the file appears, so the check's own cleanup cannot remove it. A PASS removes its attempt;
# earlier attempts stay. A check that sets its own TEMP is not covered. The child TMP/TEMP sits under the stream scratch
# root ({ScratchRoot}\streams\<repo>\impact\...), outside every repo and git work tree: tests assert that their temp
# folder has no .git or .sln above it (kit item IN-20261206163408-a8f9).
function Initialize-TrxKeeper {
    if ('StreamTrxKeeper' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
public sealed class StreamTrxKeeper : IDisposable {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateHardLink(string newName, string existing, IntPtr sa);
    readonly FileSystemWatcher w; readonly string root; readonly string keep;
    readonly HashSet<string> done = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    volatile bool stopped;
    public StreamTrxKeeper(string root, string keep) {
        this.root = root.TrimEnd('\\'); this.keep = keep;
        w = new FileSystemWatcher(this.root) { IncludeSubdirectories = true, InternalBufferSize = 65536,
            NotifyFilter = NotifyFilters.FileName | NotifyFilters.DirectoryName | NotifyFilters.LastWrite | NotifyFilters.Size };
        w.Created += (s, e) => Seen(e.FullPath); w.Changed += (s, e) => Seen(e.FullPath); w.Renamed += (s, e) => Seen(e.FullPath);
        w.EnableRaisingEvents = true;
    }
    bool TryKeep(string p) {
        lock (done) {
            if (done.Contains(p)) return true;
            if (!File.Exists(p)) return false;
            Directory.CreateDirectory(keep);
            string dest = Path.Combine(keep, p.Substring(root.Length).TrimStart('\\').Replace('\\', '_'));
            if (File.Exists(dest) || CreateHardLink(dest, p, IntPtr.Zero)) { done.Add(p); return true; }
            try { File.Copy(p, dest, false); done.Add(p); return true; } catch (IOException) { } catch (UnauthorizedAccessException) { }
            return false;
        }
    }
    void Seen(string p) {
        if (!p.EndsWith(".trx", StringComparison.OrdinalIgnoreCase) || TryKeep(p)) return;
        // A writer that shares nothing refuses the link until it closes the file: retry until then or until it is gone.
        Task.Run(async () => { for (int i = 0; i < 12000 && !stopped && File.Exists(p); i++) { if (TryKeep(p)) return; await Task.Delay(50); } });
    }
    public void Sweep() {
        if (!Directory.Exists(root)) return;
        foreach (var f in Directory.EnumerateFiles(root, "*.trx", SearchOption.AllDirectories)) {
            if (!TryKeep(f)) { try { Directory.CreateDirectory(keep); File.Copy(f, Path.Combine(keep, f.Substring(root.Length).TrimStart('\\').Replace('\\', '_')), true); } catch (IOException) { } }
        }
    }
    public void Dispose() { stopped = true; w.EnableRaisingEvents = false; w.Dispose(); }
}
'@
}
function Get-AttemptDir([string] $Name) {
    Join-Path $Repo (".streams\logs\$Group.impact\$Name\" + (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssfffZ'))
}
function Invoke-RowCheck([string] $Id) {
    $checkPath = Join-Path $Repo ".streams\checks\$Id.ps1"
    $t0 = Get-Date
    $attempt = Get-AttemptDir $Id
    $childTemp = $null
    # The child TEMP path names neither the row id nor a time stamp: a test may assert that a path built under TEMP holds
    # no tag such as "T1" or "T2", and a row id ("G39.T187") or a "yyyyMMddTHHmmss" stamp puts one there (kit item
    # IN-20261206212949-b58a). The leaf is letters a and n with digits only, unique per process and attempt.
    try {
        if (-not $script:impactScratch) { $script:impactScratch = Get-StreamScratchRoot $Repo }
        do { $childTemp = Join-Path $script:impactScratch ("impact\$Group\a$([Environment]::ProcessId)n$(Get-Random -Minimum 100000 -Maximum 999999)\tmp") } while (Test-Path -LiteralPath (Split-Path $childTemp))
    }
    catch { [Console]::Error.WriteLine("EVIDENCE $Id no scratch root: $($_.Exception.Message)") }
    $keeper = $null
    if ($childTemp) { try {
        Initialize-TrxKeeper
        $null = New-Item -ItemType Directory -Path $childTemp -Force
        $keeper = [StreamTrxKeeper]::new($childTemp, (Join-Path $attempt 'trx'))
    } catch { [Console]::Error.WriteLine("EVIDENCE $Id no trx capture: $($_.Exception.Message)") } }
    # A check reads STREAM_TASK to scope itself to its row; a value another grade left in this process names the wrong row,
    # and a since time from that row does not apply to this one.
    $prevStreamTask = $env:STREAM_TASK; $prevStreamSince = $env:STREAM_SINCE_UTC
    $prevTmp = $env:TMP; $prevTemp = $env:TEMP
    $env:STREAM_TASK = $Id; $env:STREAM_SINCE_UTC = $null
    if ($keeper) { $env:TMP = $childTemp; $env:TEMP = $childTemp }
    try {
        $out = & pwsh -NoProfile -File $checkPath -Root $Tree 2>&1 | Out-String
        $code = $LASTEXITCODE
    } finally {
        $env:STREAM_TASK = $prevStreamTask; $env:STREAM_SINCE_UTC = $prevStreamSince; $env:TMP = $prevTmp; $env:TEMP = $prevTemp
        if ($keeper) { try { $keeper.Sweep() } catch { }; $keeper.Dispose() }
        if ($childTemp) { Remove-Item -LiteralPath (Split-Path $childTemp) -Recurse -Force -ErrorAction SilentlyContinue }
    }
    # Evidence is best effort: a cleanup or write failure never changes the row's verdict.
    try {
        if ($code -eq 0) {
            Remove-Item -LiteralPath $attempt -Recurse -Force -ErrorAction SilentlyContinue
            $rowDir = Split-Path $attempt
            if (-not @(Get-ChildItem -LiteralPath $rowDir -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $rowDir -Force -ErrorAction SilentlyContinue }
        }
        else {
            $null = New-Item -ItemType Directory -Path $attempt -Force
            [IO.File]::WriteAllText((Join-Path $attempt 'output.txt'), [string]$out)
        }
    } catch { }
    $bad = @($out -split "`n" | Where-Object { $_ -match '^(FAIL|BUILD)' } | ForEach-Object { $_.Trim() })
    ('{0} {1} exit {2} {3:N0}s {4}' -f $(if ($code -eq 0) { 'PASS' } else { 'FAIL' }), $Id, $code, ((Get-Date) - $t0).TotalSeconds, ($bad -join ' | ')).TrimEnd()
}
$script:docRows = @{}
$script:impactScratch = $null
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
    $ok = ($code -eq 0 -and $failed -eq 0 -and $passed -gt 0)
    if (-not $ok -and (Test-Path -LiteralPath $trx)) {
        try {
            $attempt = Get-AttemptDir ('class-' + ($Spec -replace '[^\w.-]', '_'))
            $null = New-Item -ItemType Directory -Path $attempt -Force
            Move-Item -LiteralPath $trx -Destination (Join-Path $attempt 'impact.trx')
        } catch { }
    }
    Remove-Item -LiteralPath $resDir -Recurse -Force -ErrorAction SilentlyContinue
    '{0} class {1}:{2} exit {3} {4:N0}s passed {5} failed {6}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $leg, $cls, $code, ((Get-Date) - $t0).TotalSeconds, $passed, $failed
}
if ($LaneOut) {
    $ids = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $out = @(foreach ($id in $ids) { Invoke-RowOrValidate $id })
    Set-Content -LiteralPath $LaneOut -Value $out
    exit 0
}
# Runs $Ids in up to $Lanes lanes and returns id -> result line; the caller writes the lines in its own order.
function Invoke-LaneRows([string[]] $Ids) {
    $laneLines = @{}
    $runnable = @($Ids | ForEach-Object { [pscustomobject]@{ id = $_ } })
    if ($Lanes -le 1 -or $runnable.Count -le 1) { return $laneLines }
    $serialRx = 'docker|\bbash\b|Tests\.Browser|Tests\.E2E|playwright|Perf'
    $serial = [Collections.Generic.List[string]]::new(); $free = [Collections.Generic.List[string]]::new()
    foreach ($row in $runnable) {
        $id = [string]$row.id
        if ($script:docRows.ContainsKey($id) -or (Get-Content -Raw -LiteralPath (Join-Path $Repo ".streams\checks\$id.ps1")) -match $serialRx) { $serial.Add($id) } else { $free.Add($id) }
    }
    $laneCount = [Math]::Min($Lanes, $free.Count + 1)
    $buckets = @(1..$laneCount | ForEach-Object { , [Collections.Generic.List[string]]::new() })
    foreach ($id in $serial) { $buckets[0].Add($id) }
    # Round-robin the free rows, starting past lane 1 when it already holds the serial rows.
    $k = $(if ($serial.Count) { 1 } else { 0 })
    foreach ($id in $free) { $buckets[$k % $laneCount].Add($id); $k++ }
    $wtBase = "$(Get-StreamWorktreeRoot $Repo)-scratch"
    $diffFile = Join-Path ([IO.Path]::GetTempPath()) "impact-$Group-$PID.diff"
    # --output keeps the diff's bytes: a pipeline through PowerShell rewrites line ends and breaks the apply.
    $null = git -C $Tree diff HEAD --binary --output=$diffFile
    $lanesRun = @(); $laneTrees = [Collections.Generic.List[string]]::new()
    try {
        for ($n = 0; $n -lt $laneCount; $n++) {
            if (-not $buckets[$n].Count) { continue }
            $laneTree = $Tree
            if ($n -gt 0) {
                $laneTree = Join-Path $wtBase "impact-$Group-lane$($n + 1)-$PID"
                $null = git -C $Tree worktree add --detach $laneTree HEAD 2>&1
                if (Test-Path -LiteralPath $laneTree) { $laneTrees.Add($laneTree) }
                if ($LASTEXITCODE -ne 0) { throw "lane $($n + 1): git worktree add failed at $laneTree" }
                if ((Get-Item -LiteralPath $diffFile).Length -gt 0) {
                    $null = git -C $laneTree apply --whitespace=nowarn $diffFile 2>&1
                    if ($LASTEXITCODE -ne 0) { throw "lane $($n + 1): the dirty diff of $Tree does not apply on its HEAD" }
                }
            }
            $out = Join-Path ([IO.Path]::GetTempPath()) "impact-$Group-$PID-lane$($n + 1).txt"
            $argsList = @('-NoProfile', '-File', $PSCommandPath, '-Repo', $Repo, '-Group', $Group, '-Session', $Session, '-Tree', $laneTree, '-Only', ($buckets[$n] -join ','), '-LaneOut', $out)
            if ($ValidateDocs) { $argsList += '-ValidateDocs' }
            if ($AcceptGateFindings) { $argsList += '-AcceptGateFindings' }
            $proc = Start-Process pwsh -ArgumentList $argsList -PassThru -NoNewWindow
            [Console]::WriteLine("IMPACT-LANE $($n + 1) pid $($proc.Id) rows $($buckets[$n].Count) tree $laneTree")
            $lanesRun += [pscustomobject]@{ n = $n + 1; proc = $proc; out = $out; tree = $laneTree; ids = @($buckets[$n]) }
        }
        foreach ($l in $lanesRun) {
            $l.proc.WaitForExit()
            $got = @(if (Test-Path -LiteralPath $l.out) { Get-Content -LiteralPath $l.out })
            for ($i = 0; $i -lt $l.ids.Count; $i++) {
                $laneLines[$l.ids[$i]] = $(if ($i -lt $got.Count -and $got[$i]) { $got[$i] } else { "FAIL $($l.ids[$i]) exit 1 0s lane $($l.n) wrote no line (exit $($l.proc.ExitCode))" })
            }
        }
    } finally {
        foreach ($l in $lanesRun) {
            if (-not $l.proc.HasExited) { Stop-Process -Id $l.proc.Id -Force -ErrorAction SilentlyContinue }
            Remove-Item -LiteralPath $l.out -Force -ErrorAction SilentlyContinue
        }
        foreach ($t in $laneTrees) { $null = git -C $Tree worktree remove --force $t 2>&1 }
        Remove-Item -LiteralPath $diffFile -Force -ErrorAction SilentlyContinue
    }
    return $laneLines
}
if ($Resume) {
    if (-not (Test-Path -LiteralPath $logPath)) { "REFUSED no $Group.impact.txt to resume"; exit 2 }
    $lines = @(Get-Content -LiteralPath $logPath)
    if ($lines[0] -notmatch "^IMPACT-RETEST $([regex]::Escape($Group)) head (\S+) ") { "REFUSED $Group.impact.txt has no header"; exit 2 }
    $oldHead = $Matches[1]
    if ($oldHead -ne $head) {
        # A moved HEAD keeps the lines of rows the commits between did not touch: only rows whose write set holds a
        # changed file, and every class check, run again; the header takes the new head and keeps its start time.
        $changed = @(git -C $Tree diff --name-only $oldHead $head 2>$null | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
        if ($LASTEXITCODE -ne 0) { "REFUSED main moved from $oldHead to ${head} and git cannot diff the two: run a whole new impact retest"; exit 2 }
        $touched = [Collections.Generic.HashSet[string]]::new()
        foreach ($row in $landed) {
            foreach ($w in @($row.writeSet | ForEach-Object { ([string]$_ -replace '\\', '/').TrimEnd('/') } | Where-Object { $_ })) {
                if (@($changed | Where-Object { $_ -eq $w -or $_.StartsWith("$w/") }).Count) { $null = $touched.Add([string]$row.id); break }
            }
        }
        $lines = @($lines | Where-Object { -not ($_ -match '^(?:PASS|FAIL) class ') -and -not ($_ -match '^(?:PASS|FAIL|VALID|ACCEPTED|NO-CHECK) (\S+)' -and $touched.Contains($Matches[1])) })
        $lines[0] = $lines[0] -replace " head $([regex]::Escape($oldHead)) ", " head $head "
        [Console]::WriteLine("IMPACT-MOVED $Group head $oldHead -> $head files $($changed.Count) rows re-run $($touched.Count)$(if ($touched.Count) { ': ' + (@($touched | Sort-Object) -join ',') })")
    }
    $lines = @($lines | Where-Object { $_ -notlike 'SUMMARY *' })
    Set-Content -LiteralPath $logPath -Value $lines
    $seen = [Collections.Generic.HashSet[string]]::new()
    foreach ($l in $lines) {
        if ($l -match '^(?:PASS|FAIL) class (\S+) ') { $null = $seen.Add("class $($Matches[1])") }
        elseif ($l -match '^(?:PASS|FAIL|VALID|ACCEPTED|NO-CHECK) (\S+)') { $null = $seen.Add($Matches[1]) }
    }
    $todo = @($landed | Where-Object { -not $seen.Contains([string]$_.id) })
    [Console]::WriteLine("IMPACT-RESUME $Group head $head rows left $($todo.Count) of $($landed.Count)")
    $laneLines = Invoke-LaneRows @($todo | Where-Object { $script:docRows.ContainsKey([string]$_.id) -or (Test-Path -LiteralPath (Join-Path $Repo ".streams\checks\$($_.id).ps1")) } | ForEach-Object { [string]$_.id })
    foreach ($row in $todo) {
        if (-not $script:docRows.ContainsKey([string]$row.id) -and -not (Test-Path -LiteralPath (Join-Path $Repo ".streams\checks\$($row.id).ps1"))) { Write-ImpactLine "NO-CHECK $($row.id)"; continue }
        Write-ImpactLine $(if ($laneLines.ContainsKey([string]$row.id)) { $laneLines[[string]$row.id] } else { Invoke-RowOrValidate ([string]$row.id) })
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
    $oldHead = $Matches[1]
    if ($oldHead -ne $head) {
        # A moved HEAD keeps the lines of rows the commits between did not touch: only rows whose write set holds a
        # changed file, and every class check, run again; the header takes the new head and keeps its start time.
        $changed = @(git -C $Tree diff --name-only $oldHead $head 2>$null | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
        if ($LASTEXITCODE -ne 0) { "REFUSED main moved from $oldHead to ${head} and git cannot diff the two: run a whole new impact retest"; exit 2 }
        $touched = [Collections.Generic.HashSet[string]]::new()
        foreach ($row in $landed) {
            foreach ($w in @($row.writeSet | ForEach-Object { ([string]$_ -replace '\\', '/').TrimEnd('/') } | Where-Object { $_ })) {
                if (@($changed | Where-Object { $_ -eq $w -or $_.StartsWith("$w/") }).Count) { $null = $touched.Add([string]$row.id); break }
            }
        }
        $lines = @($lines | Where-Object { -not ($_ -match '^(?:PASS|FAIL) class ') -and -not ($_ -match '^(?:PASS|FAIL|VALID|ACCEPTED|NO-CHECK) (\S+)' -and $touched.Contains($Matches[1])) })
        $lines[0] = $lines[0] -replace " head $([regex]::Escape($oldHead)) ", " head $head "
        [Console]::WriteLine("IMPACT-MOVED $Group head $oldHead -> $head files $($changed.Count) rows re-run $($touched.Count)$(if ($touched.Count) { ': ' + (@($touched | Sort-Object) -join ',') })")
    }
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
# <G>.impact.tree names the -Tree a whole run used, so Invoke-Watchdog.ps1 keeps it for -Resume and -Retry until the
# group closes (kit item IN-20261207164005-a5a1); a run on the main tree removes a record an earlier run left.
$treeRecord = Join-Path $Repo ".streams\logs\$Group.impact.tree"
if ($Tree -ne $Repo) { Set-Content -LiteralPath $treeRecord -Value $Tree }
elseif (Test-Path -LiteralPath $treeRecord) { Remove-Item -LiteralPath $treeRecord -Force }
[Console]::WriteLine("IMPACT-RETEST $Group head $head rows $($landed.Count) classes $($Classes.Count)")
$passCount = 0; $failCount = 0; $rowCount = 0
$laneLines = Invoke-LaneRows @($landed | Where-Object { $script:docRows.ContainsKey([string]$_.id) -or (Test-Path -LiteralPath (Join-Path $Repo ".streams\checks\$($_.id).ps1")) } | ForEach-Object { [string]$_.id })
foreach ($row in $landed) {
    if (-not $script:docRows.ContainsKey([string]$row.id) -and -not (Test-Path -LiteralPath (Join-Path $Repo ".streams\checks\$($row.id).ps1"))) { Write-ImpactLine "NO-CHECK $($row.id)"; continue }
    $rowCount++
    $line = $(if ($laneLines.ContainsKey([string]$row.id)) { $laneLines[[string]$row.id] } else { Invoke-RowOrValidate ([string]$row.id) })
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