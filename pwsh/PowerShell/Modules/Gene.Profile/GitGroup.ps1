# prof git: status, push and pull for one repo's current branch.
# The repo is the folder you stand in, or -Repo <name> (a repo from this machine's profile, by folder name) or a path.
# With -Repo, prof moves this window into that repo and leaves it there.

$script:ProfGitVerbs = [ordered]@{
    status = 'What changed in the repo, and is the current branch ahead of or behind the server? (changes nothing)'
    push   = 'Save every change in the repo as one commit and send the current branch (gpush)'
    pull   = 'Bring the current branch up to date from the server (only when that needs no merge)'
    main   = 'Go to main and pull'
    new    = 'Switch to a branch by name (asks for the name; makes the branch when it does not exist yet)'
    switch = 'Check the repo, pick a branch (here or on the server), switch to it and pull it'
    pullthenpush = 'Commit your changes, merge in the server''s new commits, then push (a merge conflict opens in VS Code)'
    pushoverride = 'Same as push, but commits files whose names only look like secrets (*secret*, *.key ...) instead of stopping'
}
$script:ProfGitDetails = @{
    status = @(
        'Use it before a push or pull to see where the repo stands.',
        'Fetches from GitHub first (reads only), then lists changed files and says how many commits this branch',
        'has that GitHub does not (push sends them) and how many GitHub has that this branch does not (pull brings them).'
    )
    push   = @(
        'The gpush you know: stages everything under this folder (git add .), stops if a staged file looks like a',
        'secret (*.env, *secret*, *.key ...; prof git pushoverride commits them), commits with -Message (default',
        '"Update latest") when anything is staged, then pushes the current branch to origin (setting the upstream on the first push).',
        'gpush itself still works. The PowerShell and SQL scripts folders are repos here too: prof git push',
        'PowershellScripts replaces pps, prof git push SqlScripts replaces psql.'
    )
    pull   = @(
        'git pull --ff-only on the current branch. When this branch and GitHub both have new commits, it stops',
        'and says so instead of merging; then merge or rebase by hand.'
    )
    main   = @(
        'git switch main, then git pull --ff-only. Stops before switching when the repo has uncommitted changes,',
        'so they are not carried onto main; commit (prof git push) or put them aside first.'
    )
    new    = @(
        'git switch <name> when the branch exists here, else git switch -c <name> (a new branch from where you stand).',
        'Uncommitted changes come along to the branch. prof git push sends the new branch to the server.'
    )
    switch = @(
        'Checks the repo first (fetches, then says if it is clean, ahead or behind) and stops when there are uncommitted',
        'changes, so they are not carried to the other branch. Then lists the branches here and on the server and asks',
        'which one (or give -Branch). A branch only on the server is created here tracking it. Ends with',
        'a fast-forward to the server copy (git merge --ff-only), so you work on its latest commit. An unknown name stops; prof git new makes one.'
    )
    pullthenpush = @(
        'For a repo you change on more than one machine. 1) Commits every change here with -Message (default',
        '"Update latest"), with the same secret-name guard as push. 2) Fetches and, when the server has new commits,',
        'merges them (git merge -X renormalize @{u}; no rebase). 3) Pushes the branch (setting the upstream on the first push).',
        'When the merge conflicts it stops before pushing and opens the repo and the conflicted files in VS Code.',
        'Resolve them there (the merge editor''s Complete Merge, or just save the files without conflict markers),',
        'then run prof git pullthenpush again: it stages the resolved files, finishes the merge and pushes.',
        'Files that still hold conflict markers are opened again and nothing is pushed. To give up: git merge --abort.'
    )
    pushoverride = @(
        'For when prof git push stops on a file name such as SecretsHostContext.cs or crewchief-secrets.md that holds',
        'no secret. It does everything push does, but the secret-name guard only lists the matching files (in yellow)',
        'and commits them. It checks names only, never contents: look at the list before you run it, and keep real',
        'secrets out with .gitignore.'
    )
}
$script:ProfGitUsage = @{
    status = 'prof git status [<repo>] [-WhatIf]'
    push   = 'prof git push [<repo>] [-Message <text>] [-WhatIf]'
    pull   = 'prof git pull [<repo>] [-WhatIf]'
    main   = 'prof git main [<repo>] [-WhatIf]'
    new    = 'prof git new [<repo>] -Branch <name> [-WhatIf]'
    switch = 'prof git switch [<repo>] [-Branch <name>] [-WhatIf]'
    pullthenpush = 'prof git pullthenpush [<repo>] [-Message <text>] [-WhatIf]'
    pushoverride = 'prof git pushoverride [<repo>] [-Message <text>] [-WhatIf]'
}

$script:ProfGroups['git'] = [pscustomobject]@{
    Description = "Status, push and pull for a repo's current branch (the repo you are in, or pick one)"
    Verbs       = $script:ProfGitVerbs
    Details     = $script:ProfGitDetails
    Usage       = $script:ProfGitUsage
    Prefix      = 'Invoke-GeneProfGit'
    NeedMachine = @()
    Ask         = 'Read-GeneGitMenuParams'
    TopicParam  = 'Repo'
    TopicNames  = { @(Get-GeneKnownRepos | ForEach-Object Name) }
}

function Get-GeneLocalPath([string]$Key) {
    <# A path from this machine's profile, as the PowerShell profile loaded it ($global:GeneMachine). #>
    if (-not $global:GeneMachine) { throw 'This machine''s settings are not loaded ($global:GeneMachine). Open a new PowerShell tab so the profile loads them.' }
    return [string]$global:GeneMachine.$Key
}

function Get-GeneRepoTop([string]$Path) {
    <# The top folder of the git repo that holds Path, or $null. #>
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $null }
    $top = git -c safe.directory=* -C $Path rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $top) { return $null }
    return ([string]$top).Replace('/', '\')
}

function Get-GeneKnownRepos {
    <# Repos named in this machine's profile that exist here (every *Repo key, the script folders, AIWorkRoot): Name (folder name), Path, Key. #>
    if (-not $global:GeneMachine) { return @() }
    # The profile keeps repo paths in $global:GeneMachine and the AI keys (AIWorkRoot) in $global:GeneMachineAI.
    $all = [ordered]@{}
    foreach ($k in @($global:GeneMachine.Keys | Where-Object { $_ -like '*Repo' -or $_ -in 'PowershellScriptsDir', 'SqlScriptsDir' })) { $all[$k] = [string]$global:GeneMachine.$k }
    if ($global:GeneMachineAI -and $global:GeneMachineAI.AIWorkRoot) { $all['AIWorkRoot'] = [string]$global:GeneMachineAI.AIWorkRoot }
    $seen = @{}
    foreach ($k in $all.Keys) {
        $p = $all[$k]
        if (-not $p -or $seen.Contains($p.ToLowerInvariant()) -or -not (Test-Path -LiteralPath (Join-Path $p '.git'))) { continue }
        $seen[$p.ToLowerInvariant()] = $true
        [pscustomobject]@{ Name = (Split-Path $p -Leaf); Path = $p; Key = $k }
    }
}

function Resolve-GeneGitRepo {
    <# -Repo -> the repo's top folder. Empty = the repo of the current folder; a name = a known repo's folder name; else a path. #>
    param([string]$Repo)
    if (-not $Repo) {
        $top = Get-GeneRepoTop (Get-Location).ProviderPath
        if (-not $top) { throw "This folder is not in a git repo: $((Get-Location).ProviderPath). Go to one, or name one: prof git status <repo> ($((@(Get-GeneKnownRepos) | ForEach-Object Name) -join ', '))" }
        return $top
    }
    $hit = @(Get-GeneKnownRepos | Where-Object { $_.Name -ieq $Repo -or $_.Key -ieq $Repo }) | Select-Object -First 1
    if ($hit) { return $hit.Path }
    $top = Get-GeneRepoTop $Repo
    if ($top) { return $top }
    throw "No repo called '$Repo'. Known here: $((@(Get-GeneKnownRepos) | ForEach-Object Name) -join ', '), or give a folder path."
}

function Enter-GeneGitRepo {
    <# Resolves the repo and, when -Repo named one, moves the window there (and leaves it there). Returns the top folder. #>
    param([string]$Repo)
    $top = Resolve-GeneGitRepo -Repo $Repo
    if ($Repo) { Set-Location -LiteralPath $top }
    $branch = ([string](git -c safe.directory=* -C $top rev-parse --abbrev-ref HEAD 2>$null)).Trim()
    Write-ProfNote "Repo: $top   branch: $branch"
    return $top
}

function Get-GeneGitSync {
    <# Fetches, then compares the branch with its server copy: Fetched, Upstream (has one), Ahead, Behind, Dirty (uncommitted changes). #>
    param([Parameter(Mandatory)][string]$Top)
    git -c safe.directory=* -C $Top fetch --quiet
    $fetched = $LASTEXITCODE -eq 0
    $dirty = [bool](git -c safe.directory=* -C $Top status --porcelain)
    $counts = git -c safe.directory=* -C $Top rev-list --left-right --count 'HEAD...@{u}' 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $counts) { return [pscustomobject]@{ Fetched = $fetched; Upstream = $false; Ahead = 0; Behind = 0; Dirty = $dirty } }
    $ahead, $behind = @(([string]$counts).Trim() -split '\s+')
    [pscustomobject]@{ Fetched = $fetched; Upstream = $true; Ahead = [int]$ahead; Behind = [int]$behind; Dirty = $dirty }
}

function Invoke-GeneProfGitStatus {
    param([string]$Repo, [switch]$WhatIf)
    $top = Enter-GeneGitRepo -Repo $Repo
    $sync = Get-GeneGitSync $top
    if (-not $sync.Fetched) { Write-ProfWarn 'Could not fetch from the server; ahead/behind below is as of the last fetch.' }
    git -c safe.directory=* -C $top status -sb
    if (-not $sync.Upstream) { Write-ProfNote 'This branch is not on the server yet. prof git push sends it.'; return }
    if ($sync.Ahead -eq 0 -and $sync.Behind -eq 0) { Write-ProfNote 'Same as the server.' }
    if ($sync.Ahead -gt 0) { Write-ProfNote "$($sync.Ahead) commit(s) here are not on the server yet: prof git push sends them." }
    if ($sync.Behind -gt 0) { Write-ProfNote "$($sync.Behind) commit(s) on the server are not here yet: prof git pull brings them." }
}

function Invoke-GeneProfGitPush {
    param([string]$Repo, [string]$Message, [switch]$WhatIf)
    Invoke-GeneGitPushCore -Repo $Repo -Message $Message -WhatIf:$WhatIf
}

function Invoke-GeneProfGitPushoverride {
    param([string]$Repo, [string]$Message, [switch]$WhatIf)
    Invoke-GeneGitPushCore -Repo $Repo -Message $Message -WhatIf:$WhatIf -SkipSecretCheck
}

function Invoke-GeneGitPushCore {
    <# prof git push and pushoverride: -SkipSecretCheck commits secret-looking file names (listed) instead of stopping. #>
    param([string]$Repo, [string]$Message, [switch]$WhatIf, [switch]$SkipSecretCheck)
    $top = Enter-GeneGitRepo -Repo $Repo
    # Check against the server first, so "behind" and "nothing to do" are said plainly instead of as git's push rejection.
    $sync = Get-GeneGitSync $top
    $pull = "prof git pull$(if ($Repo) { " $Repo" })"
    if (-not $sync.Fetched) { Write-ProfWarn 'Could not fetch from the server; pushing anyway (git refuses if the server has newer commits).' }
    elseif ($sync.Behind -gt 0) {
        if (-not $sync.Dirty -and $sync.Ahead -eq 0) {
            Write-ProfNote "Nothing to commit or push here. The server has $($sync.Behind) newer commit(s): $pull brings them."
            return
        }
        throw "The server has $($sync.Behind) newer commit(s) this copy does not have. Nothing was committed or pushed. Pull first ($pull); with commits of your own here ($($sync.Ahead)), merge or rebase by hand."
    }
    elseif ($sync.Upstream -and -not $sync.Dirty -and $sync.Ahead -eq 0) {
        Write-ProfNote 'Nothing to commit or push: same as the server.'
        return
    }
    if (-not (Get-Command Git-QuickPush -ErrorAction SilentlyContinue)) { Import-Module Gene.GitTools -ErrorAction Stop }
    # Some clones belong to the other account (ai-profisee is CORP\genewe's), which git refuses as "dubious ownership".
    # Git-QuickPush runs plain git, so trust every folder through git's environment config for this one call.
    $saved = @{}; foreach ($n in 'GIT_CONFIG_COUNT', 'GIT_CONFIG_KEY_0', 'GIT_CONFIG_VALUE_0') { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
    $env:GIT_CONFIG_COUNT = '1'; $env:GIT_CONFIG_KEY_0 = 'safe.directory'; $env:GIT_CONFIG_VALUE_0 = '*'
    try { Git-QuickPush -Message $(if ($Message) { $Message } else { 'Update latest' }) -WhatIf:$WhatIf -SkipSecretCheck:$SkipSecretCheck }
    finally { foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) } }
}

function Invoke-GeneProfGitPull {
    param([string]$Repo, [switch]$WhatIf)
    $top = Enter-GeneGitRepo -Repo $Repo
    if ($WhatIf) { Write-Host '[WhatIf] Would run: git pull --ff-only' -ForegroundColor Yellow; return }
    git -c safe.directory=* -C $top pull --ff-only
    if ($LASTEXITCODE -ne 0) { throw 'git pull --ff-only stopped (see above). If this branch and the server both have new commits, merge or rebase by hand.' }
}

function Invoke-GeneProfGitMain {
    param([string]$Repo, [switch]$WhatIf)
    $top = Enter-GeneGitRepo -Repo $Repo
    if ($WhatIf) { Write-Host '[WhatIf] Would run: git switch main, then git pull --ff-only' -ForegroundColor Yellow; return }
    if (git -c safe.directory=* -C $top status --porcelain) { throw 'This repo has uncommitted changes; nothing was switched. Commit them (prof git push) or put them aside, then run prof git main again.' }
    git -c safe.directory=* -C $top switch main
    if ($LASTEXITCODE -ne 0) { throw 'git switch main stopped (see above).' }
    git -c safe.directory=* -C $top pull --ff-only
    if ($LASTEXITCODE -ne 0) { throw 'git pull --ff-only stopped (see above). If main here and the server both have new commits, merge or rebase by hand.' }
}

function Invoke-GeneProfGitNew {
    param([string]$Repo, [string]$Branch, [switch]$WhatIf)
    if (-not $Branch) { throw 'Give the branch name: prof git new [<repo>] -Branch <name> (the menu asks for it).' }
    git check-ref-format --branch $Branch 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "'$Branch' is not a valid branch name." }
    $top = Enter-GeneGitRepo -Repo $Repo
    git -c safe.directory=* -C $top show-ref --verify --quiet "refs/heads/$Branch"
    $gitArgs = if ($LASTEXITCODE -eq 0) { @('switch', $Branch) } else { @('switch', '-c', $Branch) }
    if ($WhatIf) { Write-Host "[WhatIf] Would run: git $($gitArgs -join ' ')" -ForegroundColor Yellow; return }
    git -c safe.directory=* -C $top @gitArgs
    if ($LASTEXITCODE -ne 0) { throw "git $($gitArgs -join ' ') stopped (see above)." }
}

function Get-GeneGitBranchChoices {
    <# Every branch this repo can switch to: those here (Name, Here, Current) and those only on origin (Here = $false). #>
    param([Parameter(Mandatory)][string]$Top)
    $current = ([string](git -c safe.directory=* -C $Top branch --show-current 2>$null)).Trim()
    $local = @(git -c safe.directory=* -C $Top for-each-ref --format='%(refname:short)' refs/heads | Where-Object { $_ })
    $remote = @(git -c safe.directory=* -C $Top for-each-ref --format='%(refname:short)' refs/remotes/origin |
            Where-Object { $_ -and $_ -ne 'origin' -and $_ -ne 'origin/HEAD' } | ForEach-Object { $_ -replace '^origin/', '' })
    foreach ($b in $local) { [pscustomobject]@{ Name = $b; Here = $true; Current = ($b -eq $current) } }
    foreach ($b in ($remote | Where-Object { $_ -notin $local })) { [pscustomobject]@{ Name = $b; Here = $false; Current = $false } }
}

function Invoke-GeneProfGitSwitch {
    param([string]$Repo, [string]$Branch, [switch]$WhatIf, [scriptblock]$Reader)
    $top = Enter-GeneGitRepo -Repo $Repo
    # State first: nothing is asked or switched until the repo is known to be safe to leave.
    $sync = Get-GeneGitSync $top
    if (-not $sync.Fetched) { Write-ProfWarn 'Could not fetch from the server; the branch list below is as of the last fetch.' }
    if ($sync.Dirty) {
        git -c safe.directory=* -C $top status --short
        throw 'This repo has uncommitted changes; nothing was switched. Commit them (prof git push) or put them aside, then run prof git switch again.'
    }
    if ($sync.Upstream -and $sync.Ahead -gt 0) { Write-ProfWarn "This branch has $($sync.Ahead) commit(s) the server does not have. They stay on it; prof git push sends them." }
    if ($sync.Upstream -and $sync.Behind -gt 0) { Write-ProfNote "This branch is $($sync.Behind) commit(s) behind the server (prof git pull brings them)." }
    if (-not $sync.Upstream -or ($sync.Ahead -eq 0 -and $sync.Behind -eq 0)) { Write-ProfNote 'Clean, nothing waiting to be pushed.' }

    $choices = @(Get-GeneGitBranchChoices -Top $top)
    if (-not $Branch) {
        if (-not $Reader -and [Console]::IsInputRedirected) { throw 'prof git switch needs a branch and there is no console to ask on. Give it: prof git switch [<repo>] -Branch <name>.' }
        $items = @($choices | ForEach-Object {
                [pscustomobject]@{ Name = $_.Name; Description = $(if ($_.Current) { 'current branch' } elseif ($_.Here) { 'here' } else { 'on the server only' }) }
            })
        $pick = Select-GeneMenu -Title 'Switch to which branch?' -Items $items -Reader $Reader
        if (-not $pick) { Write-ProfNote 'Cancelled; nothing was switched.'; return }
        $Branch = $pick.Name
    }
    git check-ref-format --branch $Branch 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "'$Branch' is not a valid branch name." }
    $hit = @($choices | Where-Object { $_.Name -eq $Branch }) | Select-Object -First 1
    if (-not $hit) { throw "No branch called '$Branch' here or on the server. prof git new makes one." }

    $gitArgs = if ($hit.Current) { @() } elseif ($hit.Here) { @('switch', $Branch) } else { @('switch', '--track', "origin/$Branch") }
    if ($WhatIf) {
        if ($gitArgs.Count) { Write-Host "[WhatIf] Would run: git $($gitArgs -join ' ')" -ForegroundColor Yellow }
        Write-Host '[WhatIf] Would run: git merge --ff-only @{u}' -ForegroundColor Yellow
        return
    }
    if ($gitArgs.Count) {
        git -c safe.directory=* -C $top @gitArgs
        if ($LASTEXITCODE -ne 0) { throw "git $($gitArgs -join ' ') stopped (see above)." }
    }
    else { Write-ProfNote "Already on $Branch." }
    git -c safe.directory=* -C $top rev-parse --abbrev-ref '@{u}' 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-ProfNote "$Branch is not on the server yet, so there is nothing to pull. prof git push sends it."; return }
    # The state check above already fetched. git pull --ff-only can see the same branch twice in FETCH_HEAD and refuse
    # ("Cannot fast-forward to multiple branches"), so fast-forward to the server copy directly.
    git -c safe.directory=* -C $top merge --ff-only '@{u}'
    if ($LASTEXITCODE -ne 0) { throw 'git merge --ff-only stopped (see above). If this branch and the server both have new commits, merge or rebase by hand.' }
}

# How a merge conflict is shown: opens the repo and the conflicted files in VS Code. Tests replace it.
$script:GeneGitConflictOpener = {
    param([string]$Top, [string[]]$Files)
    if (-not (Get-Command code -ErrorAction SilentlyContinue)) { Write-ProfWarn 'VS Code (code) is not on PATH; open the files above yourself.'; return }
    $paths = @($Files | ForEach-Object { Join-Path $Top $_ } | Where-Object { Test-Path -LiteralPath $_ })
    code $Top @paths
}

function Get-GeneGitConflicts {
    <# The files git still lists as unmerged (relative paths). #>
    param([Parameter(Mandatory)][string]$Top)
    @(git -c safe.directory=* -C $Top diff --name-only --diff-filter=U | Where-Object { $_ })
}

function Test-GeneGitConflictMarkers {
    <# Does this file still hold a conflict marker line (<<<<<<< or >>>>>>>)? #>
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    return [bool](Select-String -LiteralPath $Path -Pattern '^(<{7}|>{7})( |$)' -Quiet)
}

function Open-GeneGitConflicts {
    <# Lists the conflicted files, opens them in VS Code, and stops the command (throws) without pushing. #>
    param([Parameter(Mandatory)][string]$Top, [Parameter(Mandatory)][string[]]$Files, [string]$Repo)
    Write-Host "Merge conflict in $($Files.Count) file(s):" -ForegroundColor Red
    foreach ($f in $Files) { Write-Host "  $f" -ForegroundColor Red }
    & $script:GeneGitConflictOpener -Top $Top -Files $Files
    $again = "prof git pullthenpush$(if ($Repo) { " $Repo" })"
    throw "Nothing was pushed. Resolve the conflicts in VS Code and save, then run $again again: it finishes the merge and pushes. To give up instead: git merge --abort."
}

function Invoke-GeneProfGitPullthenpush {
    param([string]$Repo, [string]$Message, [switch]$WhatIf)
    $top = Enter-GeneGitRepo -Repo $Repo
    $g = @('-c', 'safe.directory=*', '-C', $top)
    $branch = ([string](git @g branch --show-current)).Trim()
    if (-not $branch) { throw 'This repo is not on a branch (detached HEAD); nothing was done. Switch to one first (prof git switch).' }
    foreach ($d in 'rebase-merge', 'rebase-apply') {
        $p = ([string](git @g rev-parse --git-path $d)).Trim()
        if (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path $top $p }
        if (Test-Path -LiteralPath $p) { throw 'A rebase is in progress here; nothing was done. Finish it (git rebase --continue) or stop it (git rebase --abort) first.' }
    }
    $merging = [bool](git @g rev-parse -q --verify MERGE_HEAD)

    if ($WhatIf) {
        if ($merging) { Write-Host '[WhatIf] A merge is in progress: would stage resolved files (or reopen conflicts in VS Code) and run git commit --no-edit' -ForegroundColor Yellow }
        else { Write-Host "[WhatIf] Would run: git add -A, secret-name check, git commit -m `"$(if ($Message) { $Message } else { 'Update latest' })`" (if anything changed)" -ForegroundColor Yellow }
        Write-Host '[WhatIf] Would run: git fetch, git merge --no-edit -X renormalize @{u} (when the server has new commits; a conflict opens in VS Code and stops)' -ForegroundColor Yellow
        Write-Host "[WhatIf] Would run: git push -u origin $branch" -ForegroundColor Yellow
        return
    }

    if ($merging) {
        # Second run after a conflict: stage what was resolved, reopen what was not, then finish the merge.
        $left = @(Get-GeneGitConflicts $top)
        $stillMarked = @($left | Where-Object { Test-GeneGitConflictMarkers -Path (Join-Path $top $_) })
        if ($stillMarked.Count) { Open-GeneGitConflicts -Top $top -Files $stillMarked -Repo $Repo }
        if ($left.Count) { git @g add -A -- @left; if ($LASTEXITCODE -ne 0) { throw 'git add of the resolved files stopped (see above).' } }
        git @g commit --no-edit --quiet
        if ($LASTEXITCODE -ne 0) { throw 'git commit of the merge stopped (see above).' }
        Write-ProfNote "Merge finished ($($left.Count) resolved file(s))."
    }
    else {
        # 1) Commit what changed here, so the merge has a clean tree to work on.
        git @g add -A
        $staged = @(git @g diff --cached --name-only | Where-Object { $_ })
        if ($staged.Count) {
            if (-not (Get-Command Get-GeneGitSensitiveFiles -ErrorAction SilentlyContinue)) { Import-Module Gene.GitTools -ErrorAction Stop }
            $suspicious = @(Get-GeneGitSensitiveFiles -Files $staged)
            if ($suspicious.Count) {
                git @g restore --staged -- . 2>$null
                foreach ($s in $suspicious) { Write-Host "  $s" -ForegroundColor Red }
                throw 'Stopped: the files above look like secrets. Nothing was committed or pushed. Add them to .gitignore (or move them out), then run again.'
            }
            git @g commit --quiet -m $(if ($Message) { $Message } else { 'Update latest' })
            if ($LASTEXITCODE -ne 0) { throw 'git commit stopped (see above). Nothing was pushed.' }
            Write-ProfNote "Committed $($staged.Count) file(s)."
        }
        else { Write-ProfNote 'No changes here to commit.' }

        # 2) Bring the server's commits in.
        $sync = Get-GeneGitSync $top
        if (-not $sync.Fetched) { throw 'Could not fetch from the server (see above). Your commit is saved here; nothing was pushed. Run again when the server is reachable.' }
        if ($sync.Upstream -and $sync.Behind -gt 0) {
            Write-ProfNote "The server has $($sync.Behind) new commit(s); merging them."
            # -X renormalize: a side committed before a .gitattributes line-ending change merges as if normalized.
            git @g merge --no-edit -X renormalize '@{u}'
            if ($LASTEXITCODE -ne 0) {
                $conflicts = @(Get-GeneGitConflicts $top)
                if ($conflicts.Count) { Open-GeneGitConflicts -Top $top -Files $conflicts -Repo $Repo }
                throw 'git merge stopped (see above). Nothing was pushed.'
            }
        }
    }

    # 3) Send it.
    $sync = Get-GeneGitSync $top
    if ($sync.Upstream -and $sync.Ahead -eq 0) { Write-ProfNote 'Nothing to push: same as the server.'; return }
    git @g push -u origin $branch
    if ($LASTEXITCODE -ne 0) { throw 'git push stopped (see above). If someone pushed in the meantime, run prof git pullthenpush again.' }
    Write-ProfNote 'Pulled and pushed: same as the server.'
}

function Read-GeneGitMenuParams {
    <# The menu's questions for one git command. Returns the parameters, or $null when the user cancels. #>
    param([Parameter(Mandatory)][string]$Verb, [scriptblock]$Reader)
    $p = [ordered]@{}
    $here = Get-GeneRepoTop (Get-Location).ProviderPath
    $items = @()
    if ($here) { $items += [pscustomobject]@{ Name = '(this folder)'; Description = $here } }
    $items += @(Get-GeneKnownRepos | Where-Object { $_.Path -ne $here } | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Description = $_.Path } })
    $items += [pscustomobject]@{ Name = '(type a folder)'; Description = '' }
    $r = Select-GeneMenu -Title 'Which repo?' -Items $items -Default 1 -Reader $Reader
    if (-not $r) { return $null }
    if ($r.Name -eq '(type a folder)') { $p.Repo = ([string](Read-GeneText -Reader $Reader -Prompt 'Repo folder')).Trim(); if (-not $p.Repo) { return $null } }
    elseif ($r.Name -ne '(this folder)') { $p.Repo = $r.Name }
    if ($Verb -in 'push', 'pullthenpush', 'pushoverride') {
        $m = ([string](Read-GeneText -Reader $Reader -Prompt 'Commit message (Enter = Update latest)')).Trim()
        if ($m) { $p.Message = $m }
    }
    if ($Verb -eq 'new') {
        $p.Branch = ([string](Read-GeneText -Reader $Reader -Prompt 'Branch name')).Trim()
        if (-not $p.Branch) { return $null }
    }
    if ($Verb -in 'push', 'pull', 'main', 'new', 'switch', 'pullthenpush', 'pushoverride' -and (Read-GeneYesNo -Question 'Dry run only (-WhatIf)?' -Reader $Reader)) { $p.WhatIf = $true }
    return $p
}
