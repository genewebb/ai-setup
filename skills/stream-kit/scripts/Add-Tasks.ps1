# Adds groups and tasks from a JSON file ({groups:[...], tasks:[...]}) under the lock.
#   -Role plan      : plan approve / import. Groups are added or updated; tasks enter as planned, or as ticketed when
#                     they arrive with a reviewed ticket and grader (import).
#   -Role integrate : fix tasks (origin integration). A fix whose write set overlaps a task that has not landed yet
#                     (planned..built, blocked) joins that task as a history note instead of becoming a second task on the
#                     same files. A fix on the files of an already integrated task becomes its own task that depends on
#                     it (a gate fail always lands here). A fix added to a group whose integration task is done reopens
#                     that task (done -> ticketed) and a closed group (-> integrating), so the suites run again.
# Refuses the whole file (writes nothing, exit 2) if any task lacks why ids, a write set or (work rows) estMinutes, or if two open tasks would
# share a file without one depending (transitively) on the other.
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [ValidateSet('plan', 'integrate')] [string] $Role,
    [Parameter(Mandatory)] [string] $Session,
    [Parameter(Mandatory)] [string] $File
)
. "$PSScriptRoot\lib\Streams.ps1"
$P = Get-StreamPaths (Resolve-Path $Repo).Path
$redZones = @(Get-RedZoneGlobs (Resolve-Path $Repo).Path)
$in = Get-Content -Raw $File | ConvertFrom-Json -AsHashtable -DateKind String -Depth 50

$problems = [Collections.Generic.List[string]]::new()
$report = [Collections.Generic.List[string]]::new()
[void](Invoke-TasksLocked $P $Session {
    param($doc)
    $open = @($doc.tasks | Where-Object { $_.state -notin @('done') -and $_.kind -notin @('gate', 'integration') })
    $ids = @($doc.tasks | ForEach-Object { $_.id })
    $new = @()
    # Every task this batch can reach, built once: the old loop rebuilt it, and walked the dependency chain twice, for
    # every (new row, open row) pair before it even looked at the write sets, so an 81-row release held the lock for
    # 15 min (kit item IN-20261010174706-ed53). The chain only matters for a pair that shares a file, so the overlap is
    # tested first. The index holds the batch's own objects, so a CHAINED edge added below is seen by later pairs.
    $known = @($doc.tasks) + @($in['tasks'])
    $byId = Get-TaskIndex $known
    # Write sets indexed once too, so each new row is compared in full only with the rows it can overlap: the pairwise
    # comparison was still ~15 s of an 81-row release's lock hold on the 1016-row board (kit item IN-20261010181957-2e7f).
    $wsIndex = New-WriteSetIndex
    foreach ($o in $open) { Add-WriteSetIndex $wsIndex $o }
    # Groups a fix may join a row of: released or integrating, not frozen, and a focus group.
    $frozen = Get-FrozenGroups $P
    $workedGroups = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    # Only an owner-set focus excludes a group: with the automatic focus every released group is still worked.
    $focus = Get-FocusGroups $doc $P
    $focusIds = if ($focus.source -eq 'config') { @($focus.groups) } else { $null }
    # Rows read from tasks.json are objects and new rows are dictionaries; StrictMode throws on a missing origin.
    function Get-RowOrigin($r) { if ($r -is [Collections.IDictionary]) { [string]$r['origin'] } elseif ($r.PSObject.Properties['origin']) { [string]$r.origin } else { '' } }
    foreach ($g in @($doc.groups)) {
        $wg = [string]$g.id
        if ([string]$g.state -in @('released', 'integrating') -and -not $frozen.Contains($wg) -and ($null -eq $focusIds -or $wg -in $focusIds)) { [void]$workedGroups.Add($wg) }
    }
    # A plan row added to a closed group is never claimed and cannot be moved out (Revise-Task.ps1 GROUP-CLOSED), so it
    # can only be blocked and retired; the batch's own group entries count, so a batch that reopens the group may add to it.
    $groupState = @{}
    foreach ($g in @($doc.groups)) { $groupState[[string]$g.id] = [string]$g.state }
    foreach ($g in @($in['groups'])) { if ($g -and $g.Contains('state')) { $groupState[[string]$g['id']] = [string]$g['state'] } }
    foreach ($t in @($in['tasks'])) {
        if (-not $t) { continue }
        if ($Role -eq 'plan' -and $groupState[[string]$t['group']] -eq 'closed') { $problems.Add("$($t.id): GROUP-CLOSED $($t['group']) is closed; add the row to an open group, or reopen the group in the same batch") }
        # An empty or malformed id is a row no script can address afterwards (Revise-Task, Update-Task, Claim-Task -Task all
        # refuse UNKNOWN-TASK), so only a data fix by hand could remove it (kit item IN-20261125212314-9aa1).
        if ([string]$t['id'] -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { $problems.Add("BAD-ID '$($t['id'])' (title '$("$($t['title'])".Substring(0, [Math]::Min(60, "$($t['title'])".Length)))'): an id is letters, digits, '.', '_' or '-', such as G1.T12") }
        if (-not @($t.why).Count) { $problems.Add("$($t.id): no REQ/AC ids in why") }
        # A kind no claim selector takes leaves the row on the board with no taker (G26 rows filed as 'test' sat unclaimed).
        if ($t.kind -and $t.kind -notin $script:TaskKinds) { $problems.Add("$($t.id): BAD-KIND '$($t.kind)' (one of $($script:TaskKinds -join ', '))") }
        if ($t.kind -notin @('gate', 'integration') -and -not @($t.writeSet).Count) { $problems.Add("$($t.id): no write set") }
        # Every work row is priced: the forecast, the critical path and the overrun flag read estMinutes, and a row that
        # carried the price under another key ("estimate") was added unpriced and silently zeroed the forecast.
        if ($t.kind -notin @('gate', 'integration') -and (Get-EstMinutes $t) -lt 1) { $problems.Add("$($t.id): no estMinutes (a positive whole number of minutes)$(if ($t.ContainsKey('estimate')) { '; found key estimate, which nothing reads' })") }
        if ($t.id -in $ids) { $problems.Add("$($t.id): id already exists") }
        $cand = if ($t.kind -in @('gate', 'integration')) { $null } else { Get-WriteSetCandidates $wsIndex $t.writeSet }
        # Every overlap is classified before any row changes: a fix that edited a parked row and then joined another
        # left the parked row depending on a fix that never became a row (kit item IN-20261125002755-7710).
        $parked = [Collections.Generic.List[object]]::new()
        $joinable = [Collections.Generic.List[object]]::new()
        foreach ($o in @($open) + @($new)) {
            if ($t.kind -in @('gate', 'integration')) { break }
            if ($null -ne $cand -and -not $cand.Contains($o)) { continue }
            if (Test-WriteSetOverlap $t.writeSet $o.writeSet) {
                if (Test-MergeOrderedOverlap $t.writeSet $o.writeSet) { continue }   # ORDERED-BY-MERGE: composition files only
                if ((Test-DependsOnChain $known $t $o.id $byId) -or (Test-DependsOnChain $known $o $t.id $byId)) { continue }
                if ($Role -eq 'integrate' -and $o.state -eq 'integrated') {
                    # landed already: a history note there would never be acted on; build on top of it instead
                    $t['dependsOn'] = @(@($t['dependsOn']) + $o.id | Where-Object { $_ } | Select-Object -Unique)
                    $report.Add("CHAINED $($t.id) after $($o.id)")
                    continue
                }
                if ($Role -eq 'integrate' -and $o.state -ne 'done' -and $o.state -ne 'building' -and (Get-RowOrigin $o) -ne 'integration' -and -not $workedGroups.Contains([string]$o.group)) {
                    # A row of a group no role works now (not released, frozen by the owner, or outside the focus groups)
                    # is never claimed, so a fix joined into it never lands and the failing group can never close (run-G17-32
                    # joined G28.R32F1 into parked G29.T004; kit item IN-20261122115223-b907).
                    $parked.Add($o); continue
                }
                if ($Role -eq 'integrate' -and $o.state -ne 'done') { $joinable.Add($o); continue }
                $problems.Add("$($t.id): write set overlaps $($o.id)")
            }
        }
        # A fix joins a row only when no parked row shares its files and that row is another fix row, is being built or
        # is claimable now: a joined fix in a row that waits on unbuilt rows holds the failing group's close behind them.
        $into = $null
        if (-not $parked.Count) {
            foreach ($o in $joinable) {
                if ((Get-RowOrigin $o) -eq 'integration' -or $o.state -eq 'building' -or (Test-BuildReady $P $doc $o)) { $into = $o; break }
            }
        }
        if ($into) {
            Add-History $into $Session $into.state "integration fix joined: $($t.title) [$(@($t.writeSet) -join ', ')]$(if ($t['note']) { " -- $($t['note'])" })"
            $report.Add("JOINED $($t.id) into $($into.id)")
            continue
        }
        # Own row: the fix lands first and every idle overlapping row is ordered after it, with the reason stated; a
        # row already being built cannot wait, so the fix is chained after it.
        foreach ($o in @($parked) + @($joinable)) {
            if ($o.state -eq 'building') {
                $t['dependsOn'] = @(@($t['dependsOn']) + $o.id | Where-Object { $_ } | Select-Object -Unique)
                $report.Add("CHAINED $($t.id) after $($o.id) (building)")
                continue
            }
            $isParked = $parked.Contains($o)
            $why = if ($isParked) { "group $($o.group) is not worked now" } else { 'that row is not claimable now' }
            $o['dependsOn'] = @(@($o['dependsOn']) + $t.id | Where-Object { $_ } | Select-Object -Unique)
            if (-not ($o['dependsWhy'] -is [Collections.IDictionary])) { $o['dependsWhy'] = [ordered]@{} }
            $o['dependsWhy'][[string]$t.id] = "integration fix $($t.id) lands first; $why"
            Add-History $o $Session $o.state "ordered after integration fix $($t.id) [$(@($t.writeSet) -join ', ')]: $why"
            $report.Add("$(if ($isParked) { 'PARKED-AFTER' } else { 'ORDERED-AFTER' }) $($o.id) after $($t.id)")
        }
        foreach ($k in @('dependsOn', 'writeSet', 'why')) { if (-not $t.ContainsKey($k) -or $null -eq $t[$k]) { $t[$k] = @() } }
        # Same rule as -AddWriteSet: one JSON element holding several comma-separated paths becomes several entries,
        # because a joined entry overlaps nothing and exports nothing (see Expand-PathList).
        $t['writeSet'] = @(Expand-PathList $t['writeSet'])
        # Every edge gets its reason (lib\Streams.ps1 Set-DependsWhyDefaults): the planner's own text is kept, the
        # mechanical ones are filled in, the rest read 'unstated' for the DEP-REVIEW board flag.
        [void](Set-DependsWhyDefaults $known $t $byId)
        if (-not $t.ContainsKey('artifacts') -or -not $t.artifacts) { $t.artifacts = [ordered]@{ ticket = $null; grader = $null; patch = $null; verdict = $null } }
        if (-not $t.ContainsKey('origin')) { $t.origin = if ($Role -eq 'integrate') { 'integration' } else { 'plan' } }
        $state = if ($t.artifacts.ticket -and $t.artifacts.grader) { 'ticketed' } else { 'planned' }
        $t.state = $state
        $t.claim = $null
        $t.history = @([ordered]@{ at = (Get-Now); by = $Session; to = $state; note = "added ($($t.origin))" })
        $new += , $t
        Add-WriteSetIndex $wsIndex $t
        $report.Add("ADDED $($t.id) $state")
        $rzHit = @(Set-RowRedZone $t $redZones $Session)
        if ($rzHit.Count) { $report.Add("RED-ZONE $($t.id) $($rzHit -join ', ')") }
    }
    $allIds = $ids + @($new | ForEach-Object { $_.id })
    foreach ($t in $new) { foreach ($d in @($t.dependsOn)) { if ($d -and $d -notin $allIds) { $problems.Add("$($t.id): depends on unknown $d") } } }
    # A NON-GATE ROW THAT DEPENDS ON ITS OWN GROUP'S INTEGRATION TASK DEADLOCKS THE GROUP, and nothing else catches
    # it: stream-integrate claims the integration task once every code, docs and mockup row in the group is
    # integrated, while Claim-Task.ps1 only offers a ticketed row whose dependencies are built or later - so the row
    # waits for the integration task and the integration task waits for the row. Measured on G1.T12 on 2026-09-30,
    # the Reference Data evidence package, which is built FROM the G1 green run (kit item IN-20260930190112-23e6).
    # Gate rows are exempt: step B does not wait for a gate, which is why seven of them carry the same edge safely.
    # The escape is a written ruling, not a quiet exception: a row that genuinely needs the shape needs the
    # integrator's step-B precondition amended for that group, as it was for G1.
    $intByGroup = @{}
    foreach ($t in @($doc.tasks) + @($new)) { if ($t['kind'] -eq 'integration') { $intByGroup[[string] $t['group']] = [string] $t['id'] } }
    foreach ($t in $new) {
        if ($t['kind'] -eq 'gate') { continue }
        $own = $intByGroup[[string] $t['group']]
        if ($own -and $own -in @($t.dependsOn)) {
            $problems.Add("$($t.id): dependsOn $own, its own group's integration task, which deadlocks $($t['group']) - the integration task waits for this row to be integrated and this row waits for the integration task to be built. Split the row so the part that needs the group's green run is a gate, or have the integrator's step-B precondition amended for this group first")
        }
    }
    # Groups close in priority order, so an integration task never waits on a row of a later group (owner ruling
    # IN-20261001193348-5979; lib\Streams.ps1 Get-LaterGroupDepProblems). The batch's own groups count, in board order.
    $allGroups = @($doc.groups) + @(@($in['groups']) | Where-Object { $_ -and $_['id'] -notin @($doc.groups | ForEach-Object { $_.id }) })
    foreach ($t in $new) { foreach ($p in (Get-LaterGroupDepProblems $allGroups (@($doc.tasks) + @($new)) $t @($t.dependsOn))) { $problems.Add("$($t.id): $p") } }
    if ($problems.Count) { return $null }
    foreach ($g in @($in['groups'])) {
        if (-not $g) { continue }
        $existing = @($doc.groups | Where-Object { $_.id -eq $g.id })
        if ($existing.Count) { foreach ($k in $g.Keys) { $existing[0][$k] = $g[$k] } } else { $doc.groups = @($doc.groups) + , $g }
        $report.Add("GROUP $($g.id) $($g.state)")
    }
    $doc.tasks = @($doc.tasks) + $new
    if ($Role -eq 'integrate') {
        # A fix filed from a suite run (fullRun) never reopens a group: a full-run failure is its own item and never
        # reopens a closed group (owner ruling 2026-12-02 21:45 EST). A gate-fail fix still reopens.
        $reopeners = @($new | Where-Object { -not $_['fullRun'] })
        foreach ($gid in @($reopeners | ForEach-Object { $_.group } | Select-Object -Unique)) {
            $fixIds = @($reopeners | Where-Object { $_.group -eq $gid } | ForEach-Object { $_.id }) -join ', '
            foreach ($it in @($doc.tasks | Where-Object { $_.group -eq $gid -and $_.kind -eq 'integration' -and $_.state -eq 'done' })) {
                Set-TaskState $it 'ticketed' 'integrate' $Session "reopened: fix task(s) $fixIds added after the suites passed; re-run before the group closes" 'other'
                $report.Add("REOPENED $($it.id)")
            }
            foreach ($g in @($doc.groups | Where-Object { $_.id -eq $gid -and $_.state -eq 'closed' })) { $g.state = 'integrating'; $report.Add("GROUP $gid integrating (reopened)") }
        }
    }
    $doc
})
if ($problems.Count) { $problems | ForEach-Object { "REFUSED $_" }; exit 2 }
$report
Add-Decision $P $Session ("Add-Tasks ({0}): {1}" -f $Role, ($report -join '; '))
# An explicit 0: every other write script ends with one, and without it a successful batch leaves $LASTEXITCODE at
# whatever a previous refusal in the same pwsh process set (measured 2026-09-30: a valid gate row was added and read
# back as exit 2 because the batch before it was refused).
exit 0
