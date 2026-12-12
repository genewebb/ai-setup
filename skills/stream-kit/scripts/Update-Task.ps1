# Changes one task under the lock: beat, state move, artifact/base fields, write-set widening, claim release.
# author/build callers must still hold the claim; if it was taken over the call writes nothing and exits 3
# (CLAIM-LOST), so a session that slept past its limit stops instead of overwriting the new owner's work. One exception:
# an author holding a live taken stream-author item that names a ticketed, unclaimed row may set that row's -Artifacts
# (alone) without a claim; anything else on such a row is REFUSED (exit 2).
# -AddWriteSet (author and build): the unit's auto-accepted widening of its own claimed row's write set (authors since
# the owner ruling of 2026-10-17: 234 of 291 author blocks were write-set leaks). Refused whole (exit 7,
# WRITESET-OVERLAP, nothing written) when a new path overlaps the write set of another task that could still collide at
# integration. A task that has landed (integrated or done) or is on this task's dependsOn chain (either way) is already
# ordered against it and never refuses the widening. Each widening is logged in decisions.md.
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Task,
    [Parameter(Mandatory)] [ValidateSet('plan', 'author', 'build', 'integrate', 'status')] [string] $Role,
    [Parameter(Mandatory)] [string] $Session,
    [string] $To = '',
    [string] $Note = '',
    [string] $Cause = '',
    [object] $Artifacts = @{},
    [object] $Base = @{},
    [string[]] $AddWriteSet = @(),
    [switch] $Beat,
    [switch] $Release
)
. "$PSScriptRoot\lib\Streams.ps1"
$P = Get-StreamPaths (Resolve-Path $Repo).Path

if ($Cause -and $Cause -notin $script:TicketCauses) { Write-Output "REFUSED BAD-CAUSE '$Cause': one of $($script:TicketCauses -join ', ')"; exit 2 }
if ($AddWriteSet.Count -and $Role -notin @('author', 'build')) { Write-Output "REFUSED -AddWriteSet is for the author and build roles only (the plan role uses Revise-Task.ps1)"; exit 2 }
# <file[,file]> is what this script's own help promises, and a shell hands that over as ONE string, so split it here
# rather than storing a path that matches nothing (see Expand-PathList).
$AddWriteSet = @(Expand-PathList $AddWriteSet)

# -Artifacts and -Base take a hashtable, or the same thing as TEXT: JSON ('{"ticket":"..."}') or a literal
# ('@{ ticket = "..." }'). Under `pwsh -File` every argument arrives as text, so a [hashtable] parameter refused to bind,
# and an author whose -Artifacts call failed that way then released G3.T369 with artifacts.ticket still null (kit item
# IN-20261004235456-523e). A literal is read by the parser as constant data only (SafeGetValue), never run.
function ConvertTo-ArgTable($Value, [string] $Name) {
    if ($null -eq $Value) { return @{} }
    if ($Value -is [Collections.IDictionary]) { return $Value }
    $text = "$Value".Trim()
    if ($text.StartsWith('{')) {
        try { return ($text | ConvertFrom-Json -AsHashtable -Depth 20) } catch { throw "REFUSED -$Name is not valid JSON: $($_.Exception.Message)" }
    }
    if ($text.StartsWith('@{')) {
        $tokens = $null; $errs = $null
        $ast = [Management.Automation.Language.Parser]::ParseInput($text, [ref] $tokens, [ref] $errs)
        $h = $ast.Find({ param($a) $a -is [Management.Automation.Language.HashtableAst] }, $true)
        if (-not $errs.Count -and $h -and $h.Extent.Text.Trim() -eq $text) {
            try { return $h.SafeGetValue() } catch { throw "REFUSED -$Name must hold constant values only: $($_.Exception.Message)" }
        }
    }
    throw "REFUSED -$Name takes a hashtable, JSON text or @{...} text, and got: $text"
}
try { $Artifacts = ConvertTo-ArgTable $Artifacts 'Artifacts'; $Base = ConvertTo-ArgTable $Base 'Base' }
catch { Write-Output "$($_.Exception.Message)"; exit 2 }

# An author working a stream-author inbox item may rewrite the ticket or grader of a row that is ticketed and not yet
# claimed by a builder (stream-author step 0), but it holds no claim on that row, so it could not record a new grader
# path: Claim-Task refuses a ticketed row to an author, and every author call here needed the claim (kit item
# IN-20261010152029-7e12, G6.T019). The live taken item stands in for the claim, for -Artifacts alone and only while
# the row is ticketed with no claim at all.
$authorHold = $null
if ($Role -eq 'author') {
    . "$PSScriptRoot\lib\Inbox.ps1"
    $authorHold = @(Read-InboxItems (Get-InboxPath $P 'stream-author') | Where-Object {
        $_.status -eq 'taken' -and $_.statusBy -eq $Session -and [string]$_.task -eq $Task -and
        (Get-InboxAgeMinutes $_) -lt $script:InboxLimitMinutes['stream-author'] }) | Select-Object -Last 1
}
$holdOnly = $Artifacts.Count -and -not ($To -or $Note -or $Base.Count -or $AddWriteSet.Count -or $Beat -or $Release)
$lost = $false
$holdRefused = ''
$manifest = ''
$overlap = @()
$added = @()
$cascaded = @()
$builtTree = ''
$capped = ''
trap { if ("$_" -like 'TRANSITION-REFUSED*') { Write-Output "$_"; exit 6 } else { break } }
[void](Invoke-TasksLocked $P $Session {
    param($doc)
    $t = Get-Task $doc $Task
    if ($Role -in @('author', 'build')) {
        if (-not $t.claim -or $t.claim.session -ne $Session) {
            if (-not $authorHold) { $script:lost = $true; return $null }
            if ($t.state -ne 'ticketed' -or $t.claim) { $script:holdRefused = "row is $($t.state)$(if ($t.claim) { ", claimed by $($t.claim.session)" }); an inbox hold covers only a ticketed row nobody has claimed"; return $null }
            if (-not $holdOnly) { $script:holdRefused = 'an inbox hold covers -Artifacts alone (no -To, -Note, -Base, -AddWriteSet, -Beat or -Release)'; return $null }
            foreach ($k in $Artifacts.Keys) { $t.artifacts[$k] = $Artifacts[$k] }
            Add-History $t $Session $t.state "artifacts $(@($Artifacts.Keys) -join ', ') set by author under inbox item $($authorHold.id) (no claim)"
            return $doc
        }
    }
    if ($AddWriteSet.Count) {
        $new = @($AddWriteSet | ForEach-Object { ConvertTo-RepoRel $_ } | Where-Object { $_ -and -not (Test-InWriteSet $_ $t.writeSet) } | Sort-Object -Unique)
        # Inside the tasks lock: the dependsOn walk runs only for a row that shares a new file, over one index built
        # once, because a walk per open row with a fresh index each time held the lock 60-90 s on a 500-row board
        # (kit item IN-20261206042140-3b1e).
        # @() around the if: an if whose branch yields an empty array assigns $null, and $null.Count throws under StrictMode
        # when every given path is already in the write set.
        $others = @(if ($new.Count) { $doc.tasks | Where-Object { $_.id -ne $t.id -and $_.state -notin @('integrated', 'done') -and $_.kind -notin @('gate', 'integration') } })
        $byIdWs = if ($others.Count) { Get-TaskIndex $doc.tasks } else { $null }
        foreach ($o in $others) {
            $hits = @(foreach ($f in $new) { if (Test-WriteSetOverlap @($f) $o.writeSet) { $f } })
            if (-not $hits.Count) { continue }
            if ((Test-DependsOnChain $doc.tasks $t $o.id $byIdWs) -or (Test-DependsOnChain $doc.tasks $o $t.id $byIdWs)) { continue }
            foreach ($f in $hits) { $script:overlap += "$f overlaps $($o.id) ($($o.state))" }
        }
        if ($script:overlap.Count) { return $null }
        if ($new.Count) {
            $t.writeSet = @($t.writeSet) + $new
            $script:added = $new
            Add-History $t $Session $t.state "write set widened (auto-accepted): $($new -join ', ')$(if ($Note) { " -- $Note" })"
        }
    }
    # Any call by the claim holder is proof of life, not only -Beat: a builder that wrote a progress -Note without
    # -Beat had its live claim broken as stale 13 minutes later (kit item IN-20261113063833-e81c).
    if ($t.claim -and ($Beat -or $t.claim.session -eq $Session)) { $t.claim.beat = Get-Now }
    foreach ($k in $Artifacts.Keys) { $t.artifacts[$k] = $Artifacts[$k] }
    if ($Base.Count) { $t['base'] = [ordered]@{}; foreach ($k in $Base.Keys) { $t.base[$k] = $Base[$k] } }
    # blocked>integrated records a verified patch that is ALREADY on main (two drains of one integrator landed G3.T019 and
    # G3.T026 while the other bounced them, and the builder then blocked them as already met; kit item
    # IN-20261001215631-6eda). It is legal only when the kept patch reverse-applies clean on the main tree, which is
    # the proof that every line of it is there.
    if ($To -eq 'integrated' -and $t.state -eq 'blocked') {
        $kept = [string] $t.artifacts['patch']
        if ($kept -and -not [IO.Path]::IsPathRooted($kept)) { $kept = Join-Path $P.Repo $kept }
        if (-not $kept -or -not (Test-Path -LiteralPath $kept)) { throw "TRANSITION-REFUSED $($t.id): blocked -> integrated needs the kept patch, and the task has none" }
        & git -C $P.Repo apply -R --check --binary --whitespace=nowarn $kept 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "TRANSITION-REFUSED $($t.id): blocked -> integrated needs the kept patch to reverse-apply clean on the main tree, and it does not, so the work is not all on main" }
    }
    # integrated>ticketed undoes only a census-held row (drain.deferCensus): its commit never happened, and the census
    # flush reverses its patch before this call, so the entry in uncommitted.json is the proof nothing of it is in HEAD.
    if ($To -eq 'ticketed' -and $t.state -eq 'integrated') {
        $ucFile = Join-Path $P.Root 'uncommitted.json'
        $held = $false
        if (Test-Path -LiteralPath $ucFile) {
            $held = [bool](@(Get-Content -LiteralPath $ucFile -Raw | ConvertFrom-Json | Where-Object { $_ -and [string]$_.id -eq [string]$t.id -and $_.PSObject.Properties['holdFor'] -and [string]$_.holdFor -eq 'census' }).Count)
        }
        if (-not $held) { throw "TRANSITION-REFUSED $($t.id): integrated -> ticketed is only for a census-held row, and uncommitted.json holds no census hold for it" }
    }
    # An author hands a row to the builders only WITH its ticket: the builder reads artifacts.ticket, and a null there
    # left G3.T369 ticketed with nothing to build from. Refused before anything is written, so the claim survives.
    if ($To -eq 'ticketed' -and $Role -eq 'author' -and -not ($t.artifacts -and [string] $t.artifacts['ticket'])) {
        throw "TRANSITION-REFUSED $($t.id): planned -> ticketed by an author needs artifacts.ticket, and the row has none (pass -Artifacts in the same call or before it)"
    }
    $from = [string]$t.state
    if ($To) {
        Set-TaskState $t $To $Role $Session $Note $Cause
        # Third quality reject since the last park: blocked in this same write, claim dropped, patch kept (plan change B3).
        if ($To -eq 'ticketed' -and $Cause -in $script:QualityCauses) {
            $rejects = @(Get-QualityRejects $t)
            if ($rejects.Count -ge $script:QualityRejectCap) {
                $why = @($rejects | ForEach-Object { $n = if ($_ -is [Collections.IDictionary]) { [string]$_['note'] } else { [string]$_.note }; $c = if ($_ -is [Collections.IDictionary]) { [string]$_['cause'] } else { [string]$_.cause }; "[$c] $n" }) -join ' || '
                Set-TaskState $t 'blocked' 'quality-cap' $Session "$($script:QualityCapTag): $($rejects.Count) quality rejects; $why"
                $t.claim = $null
                $script:capped = $why
            }
        }
        # A built row leaving built (REBASE, REVERSED, SUSPECT, a bounce before the apply) tells every building dependent
        # that stacked its patch (lib\Streams.ps1 Add-DependentBounceNotes, 2026-10-18 dependency review F6).
        $noted = Add-DependentBounceNotes $doc $t $Session $from ([string]$t.state) $Note
        foreach ($dn in $noted) { $script:cascaded += [string]$dn }
    }
    # Hand-off of a folder delivered in place carries a fingerprint, because there is no patch to carry it: without one
    # the integrator cannot tell the folder it lands from the folder the verifier graded. Written only AFTER the state
    # move is accepted, so a refused transition leaves no manifest claiming a hand-off that did not happen.
    if ($To -eq 'built' -and (Test-InPlaceWriteSet $t.writeSet)) {
        $script:manifest = Write-DeliveredManifest $P $t.id $t.writeSet
        $t.artifacts['manifest'] = $script:manifest
    }
    # A state move already wrote its note through Set-TaskState; writing it again doubled every moved row's history
    # entry (G3.T019 and G1.T12 carry each one twice).
    elseif ($Note -and -not $To -and -not $script:added.Count) { Add-History $t $Session $t.state $Note }
    $tBase = if ($To -eq 'built' -and $Role -eq 'build') { $t['base'] } else { $null }
    if ($tBase -and [string] $tBase['worktree']) { $script:builtTree = [string] $tBase['worktree'] }
    if ($Release) { $t.claim = $null }
    $doc
})
if ($lost) { Write-Output "CLAIM-LOST $Task (no longer held by $Session)"; exit 3 }
if ($holdRefused) { Write-Output "REFUSED $Task : $holdRefused"; exit 2 }
if ($overlap.Count) { $overlap | ForEach-Object { "WRITESET-OVERLAP $_" }; exit 7 }
if ($capped) {
    $qLine = "- $(Format-LocalStamp) $($script:QualityCapTag) $Task : $($script:QualityRejectCap) quality rejects, so the row is blocked with its patch kept. Rejects: $capped. Decide: release it for three more tries with Revise-Task.ps1 -Repo <repo> -Session <s> -Task $Task -Release ticketed (or planned for a new ticket), or retire it."
    if (-not (Test-Path $P.Owner)) { New-Item -ItemType Directory -Path $P.Owner -Force | Out-Null }
    Add-LineTo $P.Questions $qLine
    Add-Decision $P $Session "$($script:QualityCapTag) $Task blocked after $($script:QualityRejectCap) quality rejects"
    "$($script:QualityCapTag) $Task blocked after $($script:QualityRejectCap) quality rejects"
}
if ($manifest) { "MANIFEST $manifest" }
# The builder's ledger line is written here, appended whole, because readers hash the ledger's earlier bytes: a builder
# that wrote it by hand later fixed it with sed -i, which rewrote the whole file (kit item IN-20261128212914-2f46).
if ($builtTree) { Add-LineTo $P.Worktrees ("- {0} | {1} | {2} | built" -f $Task, $builtTree, (Get-Now)); "LEDGER $Task built" }
if ($added.Count) { Add-Decision $P $Session "$Task write set widened (auto-accepted): $($added -join ', ')$(if ($Note) { " -- $Note" })" }
if ($cascaded.Count) { "DEP-MOVED noted on building dependent(s): $($cascaded -join ', ')" }
"ok $Task"
exit 0
