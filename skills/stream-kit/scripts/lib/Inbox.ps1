# Role inboxes: <repo>\.streams\inbox\<skill>.md, one per stream skill. Append-only lines, the contract is in each
# file's header (inbox-template.md). Every write here goes through a per-file lock (CreateNew, like tasks.json), so a
# "taken" is checked against the item's latest line and appended in one step: two sessions can never both take it.
#   item : - <id> | <utc> | <from> | open | request|bug | <task or -> | <ask> | <evidence or ->
#   event: - <id> | <utc> | <by> | taken|held|woken|done|declined|forwarded | <note>

$script:InboxSkills = @('stream-plan', 'stream-author', 'stream-build', 'stream-integrate', 'stream-status', 'stream-kit', 'owner-answers')
$script:InboxLimitMinutes = @{ 'stream-author' = 30; 'stream-build' = 45; 'stream-integrate' = 20; 'stream-plan' = 30; 'stream-status' = 30; 'stream-kit' = 30; 'owner-answers' = 60 }
$script:InboxHandles = [ordered]@{
    'stream-plan'      = 'new or changed tasks, scope, write sets, dependsOn, revise a released group, answer requirement questions'
    'stream-author'    = 'rewrite a ticket or grader (e.g. a grader-suspect bounce), grader portability, RED-reason disputes'
    'stream-build'     = 'rebuild or resume a task, reuse a kept patch, a builder-side bug in a built-not-integrated patch'
    'stream-integrate' = 'retry/re-apply a patch, requeue a bounced task, suites/fix-task questions, gate follow-ups, commit problems'
    'stream-status'    = 'break or keep a claim, report or page changes, stale-state cleanup notes'
    'stream-kit'       = 'bugs or changes in the shared kit scripts (stream-kit\scripts) and the SKILL.md contracts of any role'
    # Not a role: the owner's answers, written by Send-OwnerAnswer.ps1 and applied by the coordinator.
    'owner-answers'    = 'owner answers to a questions.md line, a gates.md gate or a worktrees.md removal (Send-OwnerAnswer.ps1); the coordinator applies each'
}

function Get-InboxPath($P, [string] $Skill) {
    if ($Skill -notin $script:InboxSkills) { throw "unknown inbox '$Skill' (one of: $($script:InboxSkills -join ', '))" }
    Join-Path $P.Root "inbox\$Skill.md"
}

# Creates the inbox folder, its evidence folder and any missing inbox file from the template. Never overwrites.
function Initialize-Inboxes($P) {
    $dir = Join-Path $P.Root 'inbox'
    foreach ($d in @($dir, (Join-Path $dir 'evidence'))) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null } }
    $tpl = Get-Content -Raw (Join-Path $PSScriptRoot '..\inbox-template.md')
    foreach ($s in $script:InboxSkills) {
        $f = Join-Path $dir "$s.md"
        if (Test-Path $f) { continue }
        Write-AtomicText $f ($tpl.Replace('{{skill}}', $s).Replace('{{handles}}', $script:InboxHandles[$s]))
    }
}

# One field of a line: no pipes, no line breaks.
function ConvertTo-InboxField([string] $s) { if (-not $s) { return '-' }; (($s -replace '[\r\n]+', ' ') -replace '\s*\|\s*', ' / ').Trim() }

# Every item of one inbox, oldest first: its first (open) line's fields plus its latest status.
# The task an item is about when its task field is empty: the id that LEADS the ask, as in "G3.T121: grader C1
# defect". IN-20261001161521-42df named G3.T121 only that way, so Claim-Task's skip-over-held-rows missed it and handed
# the row to a second author twice while the holder rewrote its grader (kit item IN-20261001162407-ee8c). Only a
# leading "<id>:" counts: an ask mentions many ids, and skipping every one of them would starve the sort.
function Get-AskLeadTask([string] $Ask) {
    if ($Ask -match '^\s*([A-Za-z][A-Za-z0-9]*\.[A-Za-z0-9]+)\s*:') { $Matches[1] } else { '' }
}

# A duplicate-filing key (Send-InboxItem.ps1 -Key): flattened like a field, whitespace made '-', '' when empty.
function ConvertTo-InboxKey([string] $Key) {
    if (-not $Key) { return '' }
    $k = (ConvertTo-InboxField $Key) -replace '\s+', '-'
    if ($k -eq '-') { return '' }
    $k
}

# The key a send stored at the end of its ask as ' key=<key>', or '' when it has none.
function Get-InboxItemKey([string] $Ask) {
    if ($Ask -match '(?:^|\s)key=(\S+)\s*$') { return $Matches[1] }
    ''
}

function Read-InboxItems([string] $Path) {
    $items = [ordered]@{}
    if (-not (Test-Path $Path)) { return @() }
    foreach ($l in [IO.File]::ReadAllLines($Path)) {
        if ($l -notmatch '^- (IN-\S+) \| ') { continue }
        $f = @(($l.Substring(2)) -split ' \| ')
        # A line too short to carry a status is skipped, not read. These files are hand-editable, and the watchdog now
        # reads all six every tick: one truncated line must not throw there, or it takes the claim breaking and the
        # worktree reaper down with it.
        if ($f.Count -lt 4) { continue }
        $id = $f[0]
        if (-not $items.Contains($id)) {
            $items[$id] = [ordered]@{ id = $id; at = $f[1]; from = $f[2]
                kind = if ($f.Count -gt 4) { $f[4] } else { 'request' }; task = if ($f.Count -gt 5) { $f[5] } else { '-' }
                ask = if ($f.Count -gt 6) { $f[6] } else { '' }; evidence = if ($f.Count -gt 7) { $f[7] } else { '-' }
                status = $f[3]; statusAt = $f[1]; statusBy = $f[2]; note = ''; holdNote = '' }
            if ($items[$id].task -eq '-') { $lead = Get-AskLeadTask $items[$id].ask; if ($lead) { $items[$id].task = $lead } }
            continue
        }
        $it = $items[$id]
        # A `beat` is a HEARTBEAT UNDER THE HOLD, not a status of its own. An inbox item has nothing else to beat - a
        # task claim has Update-Task -Beat - so a holder inside one long step looked exactly like a holder that died:
        # stream-author step 7 mandates one skeptic round, one such round ran 54 minutes on 2026-09-30, and at 89
        # minutes the watchdog re-opened the item under a session that was working. Two sessions then wrote the same six
        # files inside twenty minutes, and it was the second occurrence that day (kit item IN-20260930173837-50cb).
        # It moves the hold's clock and changes nothing else, and only the holder's own beat counts.
        # A `note` line is an annotation appended after the fact, by the session that wrote the latest status line. The
        # record is append-only, so without it a wrong or placeholder note could never be corrected (kit item
        # IN-20260930175245-b92e). It leaves the status, its time and its author exactly as they were.
        if ($f[3] -eq 'note') {
            if ($f.Count -gt 4) { $it.note = ($f[4..($f.Count - 1)] -join ' | ') }
            continue
        }
        if ($f[3] -eq 'beat') {
            if ($it.status -eq 'taken' -and $it.statusBy -eq $f[2]) { $it.statusAt = $f[1] }
            continue
        }
        $it.status = $f[3]; $it.statusAt = $f[1]; $it.statusBy = $f[2]; $it.note = if ($f.Count -gt 4) { ($f[4..($f.Count - 1)] -join ' | ') } else { '' }
        # A held line's note carries its until:/after: condition; a later note line must not erase it (kit item IN-20261127171111-bc6b).
        $it.holdNote = if ($f[3] -eq 'held') { $it.note } else { '' }
    }
    @($items.Values)
}

function Get-InboxAgeMinutes($Item) {
    [int]((Get-Date).ToUniversalTime() - [datetime]::Parse($Item.statusAt, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)).TotalMinutes
}

# A `held` line parks an item until a condition is met, carried in its note as `until: <utc>` and/or
# `after: <id>[,<id>...] integrated|done` (both = whichever comes first). Returns $null for a note with neither.
function Get-InboxHoldCondition([string] $Note) {
    $c = [ordered]@{ until = $null; after = @(); state = '' }
    if ($Note -match '(?:^|;\s*)until:\s*([^\s;]+)') {
        $u = [datetime]::MinValue
        if ([datetime]::TryParse($Matches[1], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal, [ref]$u)) { $c.until = $u }
    }
    if ($Note -match '(?:^|;\s*)after:\s*([^\s;]+)\s+(integrated|done)\b') {
        $c.after = @($Matches[1] -split ',' | Where-Object { $_ }); $c.state = $Matches[2]
    }
    if ($null -eq $c.until -and -not $c.after.Count) { return $null }
    $c
}

$script:InboxTaskStateCache = $null
# Task id -> state from tasks.json, re-read only when the file changed. $null when it cannot be read: a held item's
# `after:` part then stays unmet until the status tick writes its `woken` line.
function Get-InboxTaskStates($P) {
    if (-not $P -or -not (Test-Path $P.Tasks)) { return $null }
    $stamp = (Get-Item $P.Tasks).LastWriteTimeUtc.Ticks
    if ($script:InboxTaskStateCache -and $script:InboxTaskStateCache.path -eq $P.Tasks -and $script:InboxTaskStateCache.stamp -eq $stamp) { return $script:InboxTaskStateCache.map }
    try { $doc = Get-Content -Raw $P.Tasks | ConvertFrom-Json -AsHashtable -DateKind String -Depth 50 } catch { return $null }
    $map = @{}; $seen = @{}; $grp = @{}
    foreach ($t in @($doc['tasks'])) {
        if (-not $t) { continue }
        if ($t['id']) { $map[[string]$t['id']] = [string]$t['state']; $grp[[string]$t['id']] = [string]$t['group'] }
        foreach ($h in @($t['history'])) { if ($h -and $h['by'] -and (-not $seen[[string]$h['by']] -or $seen[[string]$h['by']] -lt [string]$h['at'])) { $seen[[string]$h['by']] = [string]$h['at'] } }
        $c = $t['claim']
        if ($c -and $c['session'] -and $c['beat'] -and (-not $seen[[string]$c['session']] -or $seen[[string]$c['session']] -lt [string]$c['beat'])) { $seen[[string]$c['session']] = [string]$c['beat'] }
    }
    $script:InboxTaskStateCache = @{ path = $P.Tasks; stamp = $stamp; map = $map; seen = $seen; group = $grp }
    $map
}

# Whether a session wrote to tasks.json (a history line or a claim beat) inside the last $LimitMinutes: the board half
# of the watchdog's live-holder rule. A builder deep in one item beats its row claim, never the inbox item, so the
# item's age alone read it as dead and the next pre-stage took it from a live holder (kit item IN-20261124223506-acbf).
function Test-InboxHolderOnBoard($P, [string] $Who, [int] $LimitMinutes) {
    if (-not $P -or -not $Who -or $null -eq (Get-InboxTaskStates $P)) { return $false }
    $at = $script:InboxTaskStateCache.seen[$Who]
    if (-not $at) { return $false }
    ((Get-Date).ToUniversalTime() - [datetime]::Parse($at, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)).TotalMinutes -lt $LimitMinutes
}

# Whether a held item's condition is met now. `integrated` is met by integrated or done; `done` only by done.
function Test-InboxHoldMet($Item, $P = $null) {
    $c = Get-InboxHoldCondition $(if ($Item.holdNote) { $Item.holdNote } else { $Item.note })
    if (-not $c) { return $false }
    if ($null -ne $c.until -and (Get-Date).ToUniversalTime() -ge $c.until) { return $true }
    if (-not $c.after.Count) { return $false }
    $states = Get-InboxTaskStates $P
    if (-not $states) { return $false }
    $ok = if ($c.state -eq 'done') { @('done') } else { @('integrated', 'done') }
    foreach ($id in $c.after) { if ($states[$id] -notin $ok) { return $false } }
    $true
}

# Actionable here: open (a `woken` item too), held with its condition met, or taken but silent past the inbox's limit.
# A forwarded item is owned by the target inbox. Without $P a held item's `after:` part is not read (see above), and a
# taken item past its limit is open; with $P it stays taken while its holder still writes to the board inside that limit.
function Test-InboxOpen($Item, [string] $Skill, $P = $null) {
    if ($Item.status -in @('open', 'woken')) { return $true }
    if ($Item.status -eq 'held') { return (Test-InboxHoldMet $Item $P) }
    if ($Item.status -ne 'taken') { return $false }
    $limit = $script:InboxLimitMinutes[$Skill]
    if ((Get-InboxAgeMinutes $Item) -lt $limit) { return $false }
    -not (Test-InboxHolderOnBoard $P $Item.statusBy $limit)
}

# The rows a live inbox hold is working on, as id -> "<item> held by <session> in <inbox>". Claim-Task.ps1 skips these
# rows in its sort and Get-StreamStatus.ps1 counts them out of the claimable rows, so both read them from here: two
# copies of the rule would let the board call a row claimable that no claim will ever take. Only a TAKEN hold inside its
# inbox's silence limit counts: an open item names a row nobody is editing yet, and a dead hold must not park a row.
# The one exception is an OPEN stream-integrate item: the integrator takes it, not an author or builder, and it asks for
# a state move on the row it names, so the row is parked from the moment it is filed. G13.T056 was released planned for
# the integrator to undo planned>built, and the next author unit reclaimed it 6 s later, before the integrator took
# the item (kit item IN-20261018181037-f5b0). It parks the row only inside the integrate inbox's limit, like a hold.
# A HELD item whose condition is unmet parks its row too, with no age limit: its own until/after ends it, unless its after:
# list names that row itself. A builder that
# releases its row while a detached run it started still runs holds an item on the row until the run's expected end, so
# no other unit re-claims the row and lays a new tree beside the live run (kit item IN-20261206204608-06f5).
function Get-InboxHeldRows($P) {
    $busy = @{}
    foreach ($skill in $script:InboxSkills) {
        foreach ($it in @(Read-InboxItems (Get-InboxPath $P $skill))) {
            if ($it.status -eq 'held') {
                if (Test-InboxHoldMet $it $P) { continue }
                $hid = [string] $it.task
                # An item held until its own row lands waits ON that row and works on nothing: parking the row too means
                # the row can never land and the hold never ends (G48.T026, kit item IN-20261211205231-de11).
                $hc = Get-InboxHoldCondition $(if ($it.holdNote) { $it.holdNote } else { $it.note })
                if ($hc -and $hid -in @($hc.after)) { continue }
                if ($hid -and $hid -ne '-' -and -not $busy.Contains($hid)) { $busy[$hid] = "$($it.id) held by $($it.statusBy) in $skill until its hold ends" }
                continue
            }
            if ($it.status -ne 'taken' -and -not ($it.status -eq 'open' -and $skill -eq 'stream-integrate')) { continue }
            if ((Get-InboxAgeMinutes $it) -ge $script:InboxLimitMinutes[$skill] -and -not ($it.status -eq 'taken' -and (Test-InboxHolderOnBoard $P $it.statusBy $script:InboxLimitMinutes[$skill]))) { continue }
            $id = [string] $it.task
            if (-not $id -or $id -eq '-') { continue }
            if (-not $busy.Contains($id)) { $busy[$id] = if ($it.status -eq 'open') { "$($it.id) open for $skill" } else { "$($it.id) held by $($it.statusBy) in $skill" } }
        }
    }
    $busy
}

# A role that parks its own item with a time (`held` with `until:`) says it cannot work until then. The integrator held
# its drain item 30 min while restore on main failed on a NuGet feed fault, yet its runner launched a unit right after
# each one ended (19:08, 19:16, 19:25 EST 2026-11-29), because the built rows still gated it (kit item
# IN-20261130002559-2705). Returns the held item of $Skill with the EARLIEST `until` still ahead, as @{ id; until; by },
# or $null. A hold with only an `after:` condition backs nothing off: it has no end the runner can wait for.
# A hold on a row of a frozen group (focus.frozen) backs nothing off either: that row waits on the owner, not on the
# integrator, and a 12 h hold for frozen G35.R3F2 kept focus row G51.T003 built and undrained (kit item
# IN-20261212034505-ed04).
function Get-InboxBackoffHold($P, [string] $Skill) {
    $best = $null
    $now = (Get-Date).ToUniversalTime()
    $frozen = if (Get-Command Get-FrozenGroups -ErrorAction SilentlyContinue) { Get-FrozenGroups $P } else { $null }
    $groupOf = $null
    if ($frozen -and $frozen.Count) { [void](Get-InboxTaskStates $P); if ($script:InboxTaskStateCache) { $groupOf = $script:InboxTaskStateCache.group } }
    foreach ($it in @(Read-InboxItems (Get-InboxPath $P $Skill))) {
        if ($it.status -ne 'held' -or (Test-InboxHoldMet $it $P)) { continue }
        if ($groupOf -and $it.task -and $groupOf[[string]$it.task] -and $frozen.Contains([string]$groupOf[[string]$it.task])) { continue }
        $c = Get-InboxHoldCondition $(if ($it.holdNote) { $it.holdNote } else { $it.note })
        if (-not $c -or $null -eq $c.until -or $c.until -le $now) { continue }
        if (-not $best -or $c.until -lt $best.until) { $best = @{ id = [string]$it.id; until = $c.until; by = [string]$it.statusBy } }
    }
    $best
}

# The work files a unit changed under .streams\ since it started (tickets, graders, checks, verdicts, patches, plans),
# relative to .streams\. Bookkeeping folders and files are left out: they change on every cycle and say nothing about
# how far the work got.
function Get-StreamWorkFilesSince($P, [datetime] $SinceUtc) {
    $skip = @('logs', 'inbox', 'runners', 'idle', 'lessons', 'owner', 'suites', 'units')
    $rootLen = $P.Root.TrimEnd('\').Length + 1
    @(Get-ChildItem -LiteralPath $P.Root -Recurse -File -ErrorAction SilentlyContinue | Where-Object {
        $rel = $_.FullName.Substring($rootLen)
        $top = ($rel -split '[\\/]')[0]
        $_.LastWriteTimeUtc -ge $SinceUtc -and $top -notin $skip -and $rel -notlike 'tasks.json*' -and
            $rel -notlike '*.lock' -and $rel -ne 'decisions.md' -and $rel -ne 'config.json'
    } | Sort-Object FullName | ForEach-Object { $_.FullName.Substring($rootLen) })
}

# A runner unit of a WORK role (author, build) has its own session id, and that session never comes back once the unit
# ends. An inbox item it still holds then sat taken until the role's silence limit, and the next holder started it from
# scratch: author-202610051459-b841 took IN-20261005185715-dde9 (re-pin 67 G3 graders), re-pinned 54 of them, was ended
# at its 1800 s limit at 19:29Z, and nothing on the item said how far it got (kit item IN-20261005193358-71ec). The
# runner now re-opens each such item at once and writes a progress file in inbox\evidence\ naming the work files the
# unit changed, so the next holder CONTINUES. Returns one line per re-opened item.
function Open-UnitInboxHolds($P, [string] $Session, [datetime] $SinceUtc, [string] $How) {
    $done = [Collections.Generic.List[string]]::new()
    $files = @(Get-StreamWorkFilesSince $P $SinceUtc)
    $evDir = Join-Path $P.Root 'inbox\evidence'
    foreach ($skill in $script:InboxSkills) {
        $path = Get-InboxPath $P $skill
        if (-not (Test-Path $path)) { continue }
        $held = @(Read-InboxItems $path | Where-Object { $_.status -eq 'taken' -and $_.statusBy -eq $Session })
        if (-not $held.Count) { continue }
        [void](Invoke-InboxLocked $path $Session {
            foreach ($it in @(Read-InboxItems $path | Where-Object { $_.status -eq 'taken' -and $_.statusBy -eq $Session })) {
                if (-not (Test-Path $evDir)) { New-Item -ItemType Directory -Path $evDir -Force | Out-Null }
                $prog = Join-Path $evDir "$($it.id).progress.md"
                # The progress a holder reports lives in its beat notes, which Read-InboxItems keeps no copy of.
                $last = @([IO.File]::ReadAllLines($path) | Where-Object { $_ -like "- $($it.id) | *" } | ForEach-Object { , @($_.Substring(2) -split ' \| ') } |
                    Where-Object { $_.Count -ge 5 -and $_[2] -eq $Session -and $_[3] -in @('taken', 'beat', 'note') -and $_[4] -ne '-' } | ForEach-Object { $_[4..($_.Count - 1)] -join ' | ' }) | Select-Object -Last 1
                $body = @("## $(Get-Now) unit $Session ended ($How) holding $($it.id)", '',
                    "Unit started $($SinceUtc.ToString('yyyy-MM-ddTHH:mm:ssZ')). Its last note: $(if ($last) { $last } else { '(none)' })", '',
                    "Work files under .streams\ changed since then ($($files.Count)):")
                $body += if ($files.Count) { @($files | ForEach-Object { "- $_" }) } else { @('- (none)') }
                Add-Content -LiteralPath $prog -Value ($body + '') -Encoding utf8
                $rel = "inbox\evidence\$($it.id).progress.md"
                $mark = "RUNNER RE-OPEN, unit $Session ended $How, $($files.Count) work files changed, see $rel"
                $done.Add("REOPENED $($it.id) in ${skill}: unit $Session ended ($How); progress in $rel")
                '- {0} | {1} | {2} | open | {3} | {4} | {5} | {6}' -f $it.id, (Get-Now), (ConvertTo-InboxField "$($it.from) ($mark)"), $it.kind, $it.task, (ConvertTo-InboxField ("RE-OPENED BY THE RUNNER - $mark. CONTINUE from that file, do not restart: the files it lists were already changed by the ended unit, so check each against the ask before redoing it. " + $it.ask)), $it.evidence
            }
        })
    }
    $done.ToArray()
}

# Runs $Action under the inbox file's lock; the action appends through the returned lines (a string array).
function Invoke-InboxLocked([string] $Path, [string] $Session, [scriptblock] $Action) {
    $lock = "$Path.lock"
    $deadline = (Get-Date).AddSeconds(15)
    $fs = $null
    while (-not $fs) {
        try {
            $fs = [IO.File]::Open($lock, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
            $b = [Text.Encoding]::UTF8.GetBytes((@{ session = $Session; at = (Get-Now) } | ConvertTo-Json -Compress))
            $fs.Write($b, 0, $b.Length); $fs.Flush($true)
        } catch [IO.IOException] {
            $fs = $null
            $age = try { ((Get-Date) - (Get-Item $lock).LastWriteTime).TotalSeconds } catch { 0 }
            # Stale only when the delete works: a live holder keeps the file open and it stays, and then this waits
            # (and times out) like any other wait instead of spinning with no sleep (kit item IN-20261010161046-9992).
            if ($age -gt $script:StaleLockSeconds) { Remove-Item $lock -Force -ErrorAction SilentlyContinue; if (-not (Test-Path $lock)) { continue } }
            if ((Get-Date) -gt $deadline) { throw "inbox lock busy for 15s: $lock" }
            Start-Sleep -Milliseconds 100
        }
    }
    try {
        $lines = @(& $Action)
        foreach ($l in $lines) {
            if (-not $l) { continue }
            for ($i = 0; ; $i++) {
                try { [IO.File]::AppendAllText($Path, ($l + "`n"), [Text.UTF8Encoding]::new($false)); break }
                catch [IO.IOException] { if ($i -ge 50) { throw }; Start-Sleep -Milliseconds 100 }
            }
        }
        $lines
    } finally {
        $fs.Dispose()
        Remove-Item $lock -Force -ErrorAction SilentlyContinue
    }
}
