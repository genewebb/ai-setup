# Builds the token-cost ledger from the Claude transcripts of the stream account (2026-10-05 priority-focus-design 3.5).
#   Get-StreamCost.ps1 -Repo <repo> [-ProjectsRoot <dir>] [-Json]
# Reads <ProjectsRoot>\<project>\*.jsonl and <ProjectsRoot>\<project>\*\subagents\*.jsonl from the byte cursor in
# .streams\cost\cursor.json (one entry per full path), prices each deduplicated assistant message (lib\Cost.ps1) with
# .streams\cost\prices.json (copied from cost-prices.json beside this script on first run), attributes it, appends to
# .streams\cost\ledger.jsonl and rewrites .streams\cost\summary.json. The project folder is the repo path with EACH
# non-alphanumeric character as '-' (D:\devops\repos\speedmerchants -> D--devops-repos-speedmerchants). -ProjectsRoot  # example-path
# defaults to CLAUDE_CONFIG_DIR\projects (the stream account's own folder), else ~\.claude\projects; a missing project
# folder prints NO-PROJECT <path> instead of a silent zero.
# Attribution:
#   Claude sessionId -> stream session: a runner result (.streams\logs\runner\*\<stamp>-<session>.json, session_id; a
#   headless -p result carries session_id only, so the stream session comes from the file name and the role from its
#   prefix) or a session file (.streams\sessions\<sessionId>.json, written by the owner's tab launcher for long /loop
#   sessions), else the session's own transcript, read once (lib\Cost.ps1 Find-TranscriptSession: its '/stream-<role>'
#   command and the '-Session <id>' it passed most; the find is kept as a session file with source 'transcript'). Rows
#   already in the ledger as unattributed are re-attributed in place when their session resolves (REATTRIBUTED <n>);
#   stream session -> task: the row whose history that session wrote, while the message falls inside that session's
#   span on the row (its first entry minus 30 min to its last entry plus 10 min); the latest such entry at or before
#   the message wins, else the first after it. Outside every span the task is '-': a long session's spend after it
#   left a row is not charged to that row. -> group: the task's group.
# A message no mapping covers is kept with role 'unattributed' and streamSession '-', never dropped: the page shows the
# share. A subagent row (agentId set) carries its parent session's attribution (its lines carry the parent sessionId).
# The newest message of a file is held until a later message starts or the file has been quiet for
# STREAM_COST_QUIET_MINUTES (10): its usage line repeats and grows while it streams, and the last line wins.
# One run at a time: .streams\cost\cost.lock; a second run prints COST-BUSY and exits 4. The cursor records the
# ledger's length, and a ledger tail past it (a crash between the append and the cursor write) is cut back first, so
# no message is counted twice. A file that cannot be read prints SKIP <file> <reason> and the rest are still read.
param(
    [Parameter(Mandatory)] [string] $Repo,
    [string] $ProjectsRoot = '',
    [switch] $Json
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\Streams.ps1"
. "$PSScriptRoot\lib\Cost.ps1"
$Repo = (Resolve-Path $Repo).Path
$P = Get-StreamPaths $Repo
$costDir = Join-Path $P.Root 'cost'
New-Item -ItemType Directory -Path $costDir -Force | Out-Null
if (-not $ProjectsRoot) {
    $cfg = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
    $ProjectsRoot = Join-Path $cfg 'projects'
}
try { $lock = [IO.File]::Open((Join-Path $costDir 'cost.lock'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
catch [IO.IOException] { 'COST-BUSY another Get-StreamCost run holds .streams\cost\cost.lock'; exit 4 }
$code = 0
try {
$pricesPath = Join-Path $costDir 'prices.json'
if (-not (Test-Path $pricesPath)) { Copy-Item (Join-Path $PSScriptRoot 'cost-prices.json') $pricesPath }
$prices = Read-Prices $pricesPath
$project = Join-Path $ProjectsRoot ($Repo.TrimEnd('\') -replace '[^A-Za-z0-9]', '-')
$cursorPath = Join-Path $costDir 'cursor.json'
$cursor = if (Test-Path $cursorPath) { Get-Content -Raw $cursorPath | ConvertFrom-Json -AsHashtable } else { @{} }
if ($cursor['files'] -isnot [Collections.IDictionary]) { $cursor['files'] = @{} }
# Windows paths ignore case, but ConvertFrom-Json -AsHashtable keys do not: a key written as C:\temp missed the
# enumerated C:\Temp and the file was read again from 0, counting every row twice. Two keys that differ only in case
# keep the larger offset.
$ciFiles = [hashtable]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($k in @($cursor['files'].Keys)) {
    $v = $cursor['files'][$k]
    $old = $ciFiles[$k]
    if ($old -is [Collections.IDictionary] -and $v -is [Collections.IDictionary] -and [long]$old['offset'] -ge [long]$v['offset']) { continue }
    $ciFiles[$k] = $v
}
$cursor['files'] = $ciFiles
$ledgerPath = Join-Path $costDir 'ledger.jsonl'
# Cut back a ledger tail the cursor never recorded (crash between the append and the cursor write).
if ($null -ne $cursor['ledgerBytes'] -and (Test-Path $ledgerPath)) {
    $want = [long]$cursor['ledgerBytes']
    $lf = [IO.File]::Open($ledgerPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read)
    try { if ($lf.Length -gt $want) { $lf.SetLength($want) } } finally { $lf.Dispose() }
}
$utc = { param([string] $s) [datetime]::Parse($s, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal) }
$quiet = 10.0
if ($env:STREAM_COST_QUIET_MINUTES) { $quiet = [double]$env:STREAM_COST_QUIET_MINUTES }

function Get-RoleFromSession([string] $Session) {
    $pre = ($Session -split '-')[0].ToLowerInvariant()
    if ($script:SessionRoleAlias.ContainsKey($pre)) { $pre = $script:SessionRoleAlias[$pre] }
    if ($pre -in @('author', 'build', 'integrate', 'plan', 'status', 'kit', 'coordinator')) { return $pre }
    'unknown'
}

# ---- maps ----
$doc = Read-Tasks $P
$sessionOf = @{}    # claude sessionId -> @{ streamSession; role; outcome }
foreach ($f in @(Get-ChildItem (Join-Path $P.Root 'logs\runner') -Recurse -File -Filter '*.json' -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'state.json' -and $_.Name -notlike '*.waiting.json' })) {
    try { $o = Get-Content -Raw $f.FullName | ConvertFrom-Json -AsHashtable } catch { continue }
    if ($o -isnot [Collections.IDictionary] -or -not $o['session_id']) { continue }
    # Start-StreamRunner names a result <stamp>-<session>.json; the session is everything after the first '-'.
    $base = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    $fromName = if ($base.Contains('-')) { $base.Substring($base.IndexOf('-') + 1) } else { '' }
    $ss = if ($o['session']) { [string]$o['session'] } else { $fromName }
    $role = if ($o['role']) { [string]$o['role'] } elseif ($ss) { Get-RoleFromSession $ss } else { '' }
    if ($script:SessionRoleAlias.ContainsKey($role)) { $role = $script:SessionRoleAlias[$role] }
    $sessionOf[[string]$o['session_id']] = @{ streamSession = $ss; role = $role; outcome = (Get-UnitOutcome $o) }
}
foreach ($f in @(Get-ChildItem (Join-Path $P.Root 'sessions') -File -Filter '*.json' -ErrorAction SilentlyContinue)) {
    try { $o = Get-Content -Raw $f.FullName | ConvertFrom-Json -AsHashtable } catch { continue }
    if ($o -isnot [Collections.IDictionary]) { continue }
    $sid = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    if (-not $sessionOf.ContainsKey($sid)) { $sessionOf[$sid] = @{ streamSession = [string]$o['streamSession']; role = [string]$o['role']; outcome = '' } }
}
# A Claude session neither map covers is looked up once in its own transcript (lib\Cost.ps1 Find-TranscriptSession):
# a long /loop session that predates .streams\sessions. A find is kept as a session file (source 'transcript'); a miss
# is kept in the cursor (noSession), so no transcript is scanned twice.
if ($cursor['noSession'] -isnot [Collections.IDictionary]) { $cursor['noSession'] = @{} }
function Get-SessionMap([string] $Sid) {
    if (-not $Sid) { return $null }
    if ($sessionOf.ContainsKey($Sid)) { return $sessionOf[$Sid] }
    if ($cursor['noSession'].Contains($Sid)) { return $null }
    $found = Find-TranscriptSession (Join-Path $project "$Sid.jsonl") $Sid
    if (-not $found) { $cursor['noSession'][$Sid] = Get-Now; return $null }
    $sdir = Join-Path $P.Root 'sessions'; New-Item -ItemType Directory -Path $sdir -Force | Out-Null
    Write-AtomicText (Join-Path $sdir "$Sid.json") ([ordered]@{ streamSession = $found.streamSession; role = $found.role; source = 'transcript'; at = Get-Now } | ConvertTo-Json)
    $sessionOf[$Sid] = @{ streamSession = $found.streamSession; role = $found.role; outcome = '' }
    $sessionOf[$Sid]
}
$spans = @{}        # stream session -> list of @{ task; group; first; last; ats = sorted [datetime[]] }
foreach ($t in @($doc['tasks'])) {
    $mine = @{}
    foreach ($h in @($t['history'])) {
        if ($h -isnot [Collections.IDictionary]) { continue }
        $by = [string]$h['by']; if (-not $by -or -not $h['at']) { continue }
        try { $hat = & $utc ([string]$h['at']) } catch { continue }
        if (-not $mine.ContainsKey($by)) { $mine[$by] = [Collections.Generic.List[datetime]]::new() }
        $mine[$by].Add($hat)
    }
    foreach ($by in $mine.Keys) {
        $ats = @($mine[$by] | Sort-Object)
        if (-not $spans.ContainsKey($by)) { $spans[$by] = [Collections.Generic.List[object]]::new() }
        $spans[$by].Add(@{ task = [string]$t['id']; group = [string]$t['group']; first = $ats[0]; last = $ats[-1]; ats = $ats })
    }
}
function Get-TaskAt([string] $StreamSession, [datetime] $At) {
    $sp = $spans[$StreamSession]; if (-not $sp) { return $null }
    $best = $null; $bestAt = [datetime]::MinValue; $next = $null; $nextAt = [datetime]::MaxValue
    foreach ($s in $sp) {
        if ($At -lt $s.first.AddMinutes(-30) -or $At -gt $s.last.AddMinutes(10)) { continue }
        foreach ($a in $s.ats) {
            if ($a -le $At) { if ($a -gt $bestAt) { $best = $s; $bestAt = $a } }
            elseif ($a -lt $nextAt) { $next = $s; $nextAt = $a }
        }
    }
    if ($best) { $best } else { $next }
}

# ---- read ----
# Subagent folders are listed one by one: Get-ChildItem '<project>\*\subagents' -File returns NOTHING (the wildcard
# matches the folders themselves, and -File then drops them), measured 2026-10-05.
$files = @()
$skipped = [Collections.Generic.List[string]]::new()
if (-not (Test-Path -LiteralPath $project)) { $skipped.Add("NO-PROJECT $project") }
else {
    $files = @(Get-ChildItem -LiteralPath $project -File -Filter '*.jsonl') +
        @(Get-ChildItem -LiteralPath $project -Directory | ForEach-Object { Join-Path $_.FullName 'subagents' } | Where-Object { Test-Path -LiteralPath $_ } |
            ForEach-Object { Get-ChildItem -LiteralPath $_ -File -Filter '*.jsonl' })
}
$added = 0; $addedUsd = 0.0
$sb = [Text.StringBuilder]::new()
$now = [datetime]::UtcNow
foreach ($f in $files) {
    $key = $f.FullName
    $c = $cursor['files'][$key]
    $from = if ($c -is [Collections.IDictionary]) { [long]$c['offset'] } else { 0 }
    $skip = if ($c -is [Collections.IDictionary]) { [string]$c['lastMessageId'] } else { '' }
    if ($from -ge $f.Length) { continue }
    $got = [Collections.Generic.List[object]]::new()
    try {
        # Chunked: read until a read makes no progress, then flush the held newest message once the file is quiet.
        while ($true) {
            $r = Read-TranscriptUsage $key $from $skip
            foreach ($row in $r.rows) { $got.Add($row) }
            if ($r.offset -le $from) { break }
            $from = $r.offset; $skip = $r.lastMessageId
        }
        if (($now - $f.LastWriteTimeUtc).TotalMinutes -ge $quiet) {
            $r = Read-TranscriptUsage $key $from $skip -Flush
            foreach ($row in $r.rows) { $got.Add($row) }
            $from = $r.offset; $skip = $r.lastMessageId
        }
    } catch {
        $skipped.Add("SKIP $key $($_.Exception.Message)")
        continue
    }
    foreach ($row in $got) {
        $map = Get-SessionMap $row.sessionId
        $streamSession = if ($map -and $map.streamSession) { $map.streamSession } else { '-' }
        $role = if ($streamSession -eq '-') { 'unattributed' } elseif ($map.role) { $map.role } else { Get-RoleFromSession $streamSession }
        $at = try { & $utc $row.at } catch { [datetime]::MinValue }
        $ev = if ($streamSession -ne '-') { Get-TaskAt $streamSession $at } else { $null }
        $usd = ConvertTo-Usd $prices $row.model @{ in = $row.in; out = $row.out; cacheRead = $row.cacheRead; cacheWrite5m = $row.cacheWrite5m; cacheWrite1h = $row.cacheWrite1h }
        $line = [ordered]@{ at = $row.at; sessionId = $row.sessionId; agentId = $row.agentId; messageId = $row.messageId; streamSession = $streamSession; role = $role
            task = $(if ($ev) { $ev.task } else { '-' }); group = $(if ($ev) { $ev.group } else { '-' }); model = $row.model
            in = $row.in; out = $row.out; cacheRead = $row.cacheRead; cacheWrite5m = $row.cacheWrite5m; cacheWrite1h = $row.cacheWrite1h
            usd = $usd; unitOutcome = $(if ($map) { $map.outcome } else { '' }) }
        [void]$sb.Append(($line | ConvertTo-Json -Compress)).Append("`n")
        $added++; if ($null -ne $usd) { $addedUsd += $usd }
    }
    $cursor['files'][$key] = @{ offset = $from; lastMessageId = $skip }
}
# Ledger first, then cursor (with the ledger's new length): a crash between the two leaves a tail the next run cuts back.
if ($sb.Length) { [IO.File]::AppendAllText($ledgerPath, $sb.ToString()) }
$cursor['ledgerBytes'] = if (Test-Path $ledgerPath) { (Get-Item $ledgerPath).Length } else { 0 }
Write-AtomicText $cursorPath ($cursor | ConvertTo-Json -Depth 5)

# ---- summary state ----
# The sums behind summary.json are kept in .streams\cost\summary-state.json with the ledger length they cover, so a run
# folds in only the rows appended since the last one. Re-reading the whole ledger every run took about 10 min at 968k
# rows (355 MB, measured 2026-12-11) and held the status tick 15 min. The state is rebuilt from the whole ledger only
# when it is missing, from another version, or the ledger bytes just before its length no longer match its tail.
$statePath = Join-Path $costDir 'summary-state.json'
$roles24 = @('plan', 'integrate', 'kit', 'coordinator')
$acc = { param($d, $k, $v, [bool] $neg) if (-not $d.Contains($k)) { $d[$k] = 0.0 }; $x = [math]::Round([double]$d[$k] + $v, 4); if ($neg -and [math]::Abs($x) -lt 0.00005) { $d.Remove($k) } else { $d[$k] = $x } }
function New-SumState {
    [ordered]@{ version = 1; ledgerBytes = 0; tail = ''; total = 0.0; unattributed = 0.0; unpriced = 0; rows = 0
        byRole = [ordered]@{}; byDay = [ordered]@{}; byGroup = [ordered]@{}; byTask = [ordered]@{}; byOutcome = [ordered]@{}; byModel = [ordered]@{}
        byTaskRole = [ordered]@{}; recent = [Collections.Generic.List[object]]::new(); pendingSids = [ordered]@{}; pendingModels = [ordered]@{} }
}
# Hex of the last 64 bytes before $Length: a ledger rewritten or cut since the state was saved no longer matches it.
function Get-LedgerTail([long] $Length) {
    if ($Length -le 0 -or -not (Test-Path $ledgerPath)) { return '' }
    $n = [int][math]::Min(64, $Length)
    $fs = [IO.File]::Open($ledgerPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try { $fs.Position = $Length - $n; $b = [byte[]]::new($n); $fs.ReadExactly($b, 0, $n); [Convert]::ToHexString($b) } finally { $fs.Dispose() }
}
# Adds ($Sign 1) or takes back ($Sign -1) one row's spend; a bucket taken back to 0 is removed, as a rebuild would.
function Add-SumRow($St, $O, [int] $Sign) {
    $St.rows += $Sign
    if ($null -eq $O['usd']) { $St.unpriced += $Sign; return }
    $v = $Sign * [double]$O['usd']; $neg = $Sign -lt 0
    $St.total = [math]::Round([double]$St.total + $v, 4)
    if ($O['role'] -eq 'unattributed') { $St.unattributed = [math]::Round([double]$St.unattributed + $v, 4) }
    $day = [string]$O['at']; if ($day.Length -ge 10) { $day = $day.Substring(0, 10) }
    & $acc $St.byRole ([string]$O['role']) $v $neg
    & $acc $St.byDay $day $v $neg
    & $acc $St.byGroup ([string]$O['group']) $v $neg
    & $acc $St.byTask ([string]$O['task']) $v $neg
    & $acc $St.byModel ([string]$O['model']) $v $neg
    if ($O['unitOutcome']) { & $acc $St.byOutcome ([string]$O['unitOutcome']) $v $neg }
    # Per task and role (Priority.html stage costs).
    $tk = [string]$O['task']
    if ($tk -and $tk -ne '-') {
        if (-not $St.byTaskRole.Contains($tk)) { $St.byTaskRole[$tk] = [ordered]@{} }
        & $acc $St.byTaskRole[$tk] ([string]$O['role']) $v $neg
        if ($St.byTaskRole[$tk].Count -eq 0) { $St.byTaskRole.Remove($tk) }
    }
}
# Rows of the last 24 h that feed byOutcome24h (runner outcomes: the idle-launch flag) and bySessionHour (spend per
# long-session hour: the no-work flag; Build-CostPage.ps1 compares it with the hours the session wrote anything). Never
# the status role, whose watchdog ticks write nothing by design (final review I8). Kept as [at, usd, outcome, session].
function Add-Recent($St, $O) {
    if ($null -eq $O['usd']) { return }
    $rowAt = $null; try { $rowAt = & $utc ([string]$O['at']) } catch { return }
    if (($now - $rowAt).TotalHours -gt 24) { return }
    $oc = [string]$O['unitOutcome']; $ssn = [string]$O['streamSession']
    if ($oc -or ($ssn -and $ssn -ne '-' -and [string]$O['role'] -in $roles24)) { $St.recent.Add(@([string]$O['at'], [double]$O['usd'], $oc, $ssn)) }
}
# A row still unattributed or unpriced: the next run looks its session or model up again, without reading the ledger.
function Add-Pending($St, $O) {
    if ([string]$O['streamSession'] -eq '-' -and $O['sessionId']) { $St.pendingSids[[string]$O['sessionId']] = 1 }
    if ($null -eq $O['usd']) { $St.pendingModels[[string]$O['model']] = 1 }
}
function Add-LedgerRows($St, [long] $From) {
    if (-not (Test-Path $ledgerPath)) { return }
    $fs = [IO.File]::Open($ledgerPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        $fs.Position = $From
        $rd = [IO.StreamReader]::new($fs, [Text.UTF8Encoding]::new($false))
        while ($null -ne ($l = $rd.ReadLine())) {
            if (-not $l) { continue }
            try { $o = $l | ConvertFrom-Json -AsHashtable -DateKind String } catch { continue }
            Add-SumRow $St $o 1; Add-Recent $St $o; Add-Pending $St $o
        }
    } finally { $fs.Dispose() }
}
$ledgerLen = if (Test-Path $ledgerPath) { (Get-Item $ledgerPath).Length } else { 0 }
$st = $null
if (Test-Path $statePath) {
    try {
        $st = Get-Content -Raw $statePath | ConvertFrom-Json -AsHashtable -DateKind String
        if ([int]$st['version'] -ne 1 -or [long]$st['ledgerBytes'] -gt $ledgerLen -or [string]$st['tail'] -ne (Get-LedgerTail ([long]$st['ledgerBytes']))) { $st = $null }
    } catch { $st = $null }
}
if ($st) {
    # Rows older than 24 h leave the recent window.
    $keep = [Collections.Generic.List[object]]::new()
    foreach ($e in @($st['recent'])) { try { if (($now - (& $utc ([string]$e[0]))).TotalHours -le 24) { $keep.Add(@($e)) } } catch { } }
    $st['recent'] = $keep
    Add-LedgerRows $st ([long]$st['ledgerBytes'])
} else {
    $st = New-SumState
    Add-LedgerRows $st 0
    $skipped.Add('SUMMARY-REBUILT from the whole ledger')
}

# ---- re-attribute and re-price ----
# A row written unattributed (by a version that had no transcript lookup, or before its session file existed) is
# attributed in place once its session resolves. A row written UNPRICED (usd null: its model had no row in prices.json
# when it was read; on 2026-10-06 claude-opus-5 and claude-sonnet-5 were missing and 1,300 author rows summed to $0)
# is priced in place once prices.json names its model; the token counts are on the row, so no transcript is re-read.
# The ledger is read and rewritten only when a pending session or model now resolves; each changed row's spend moves
# in the state, then the cursor and the state record the ledger's new length.
$resolve = @{}; $models = @{}
foreach ($sid in @($st['pendingSids'].Keys)) { $m = Get-SessionMap $sid; if ($m -and $m.streamSession) { $resolve[$sid] = $m } }
foreach ($md in @($st['pendingModels'].Keys)) { if ($null -ne (ConvertTo-Usd $prices $md @{ in = 0; out = 0; cacheRead = 0; cacheWrite5m = 0; cacheWrite1h = 0 })) { $models[$md] = 1 } }
if ($resolve.Count -or $models.Count) {
    foreach ($sid in $resolve.Keys) { $st['pendingSids'].Remove($sid) }
    foreach ($md in $models.Keys) { $st['pendingModels'].Remove($md) }
    $tmp = "$ledgerPath.tmp"; $changed = 0; $repriced = 0
    $w = [IO.StreamWriter]::new($tmp, $false, [Text.UTF8Encoding]::new($false))
    try {
        foreach ($l in [IO.File]::ReadLines($ledgerPath)) {
            if (-not $l) { continue }
            if ($l.Contains('"streamSession":"-"') -or $l.Contains('"usd":null')) {
                $o = $null; try { $o = $l | ConvertFrom-Json -AsHashtable -DateKind String } catch { }
                if ($o) {
                    $old = @{}; foreach ($k in @($o.Keys)) { $old[$k] = $o[$k] }
                    $rowChanged = $false
                    $map = $resolve[[string]$o['sessionId']]
                    if ([string]$o['streamSession'] -eq '-' -and $map) {
                        $o['streamSession'] = $map.streamSession
                        $o['role'] = if ($map.role) { $map.role } else { Get-RoleFromSession $map.streamSession }
                        $at = try { & $utc ([string]$o['at']) } catch { [datetime]::MinValue }
                        $ev = Get-TaskAt $map.streamSession $at
                        $o['task'] = if ($ev) { $ev.task } else { '-' }; $o['group'] = if ($ev) { $ev.group } else { '-' }
                        $rowChanged = $true
                    }
                    if ($null -eq $o['usd'] -and $models.Contains([string]$o['model'])) {
                        $usd = ConvertTo-Usd $prices ([string]$o['model']) @{ in = $o['in']; out = $o['out']; cacheRead = $o['cacheRead']; cacheWrite5m = $o['cacheWrite5m']; cacheWrite1h = $o['cacheWrite1h'] }
                        if ($null -ne $usd) { $o['usd'] = $usd; $repriced++; $rowChanged = $true }
                    }
                    if ($rowChanged) {
                        Add-SumRow $st $old -1; Add-SumRow $st $o 1; Add-Recent $st $o; Add-Pending $st $o
                        $l = $o | ConvertTo-Json -Compress; $changed++
                    }
                }
            }
            $w.Write($l); $w.Write("`n")
        }
    } finally { $w.Dispose() }
    if ($changed) {
        [IO.File]::Move($tmp, $ledgerPath, $true)
        $cursor['ledgerBytes'] = (Get-Item $ledgerPath).Length
    } else { Remove-Item -LiteralPath $tmp -Force }
    if ($changed - $repriced) { $skipped.Add("REATTRIBUTED $($changed - $repriced) rows") }
    if ($repriced) { $skipped.Add("REPRICED $repriced rows") }
}
# The lookups above may have added noSession entries even when no row changed.
Write-AtomicText $cursorPath ($cursor | ConvertTo-Json -Depth 5)
$st['ledgerBytes'] = if (Test-Path $ledgerPath) { (Get-Item $ledgerPath).Length } else { 0 }
$st['tail'] = Get-LedgerTail ([long]$st['ledgerBytes'])
Write-AtomicText $statePath ($st | ConvertTo-Json -Depth 6 -Compress)

# ---- summary ----
$sum = [ordered]@{ at = Get-Now; pricesVersion = [string]$prices['version']; added = $added; addedUsd = [math]::Round($addedUsd, 4); total = [double]$st['total']; unattributed = [double]$st['unattributed']; unpriced = [int]$st['unpriced']
    byRole = $st['byRole']; byDay = $st['byDay']; byGroup = $st['byGroup']; byTask = $st['byTask']; byOutcome = $st['byOutcome']; byModel = $st['byModel']; rows = [int]$st['rows']; skipped = @($skipped)
    byTaskRole = $st['byTaskRole']; byOutcome24h = [ordered]@{}; bySessionHour = [ordered]@{} }
foreach ($e in $st['recent']) {
    $v = [double]$e[1]
    if ($e[2]) { & $acc $sum.byOutcome24h ([string]$e[2]) $v $false; continue }
    $ssn = [string]$e[3]
    if (-not $sum.bySessionHour.Contains($ssn)) { $sum.bySessionHour[$ssn] = [ordered]@{} }
    & $acc $sum.bySessionHour[$ssn] ((& $utc ([string]$e[0])).ToString('yyyy-MM-ddTHH')) $v $false
}
$sum.unattributedPct = if ($sum.total) { [math]::Round(100.0 * $sum.unattributed / $sum.total, 1) } else { 0 }
Write-AtomicText (Join-Path $costDir 'summary.json') ($sum | ConvertTo-Json -Depth 6)
if ($Json) { $sum | ConvertTo-Json -Depth 6 }
else {
    $skipped
    "COST +$added rows +`$$([math]::Round($addedUsd, 2)) total `$$([math]::Round($sum.total, 2)) unattributed $($sum.unattributedPct)% ($($files.Count) files)"
}
} finally { $lock.Dispose() }
exit $code
