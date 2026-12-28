<#
.SYNOPSIS
    Daily 4:00 AM GitHub sync for F:\ drive (pc, shared-brain, secrets, docker/*, Projects/*).
    - Syncs Antigravity config, DeepSeek Harness profiles, and .env files into pc/ and secrets/
    - Initializes & creates new GitHub repos for any new folder in docker/ or Projects/
    - Updates F:\pc\repos.json automatically when new repos are created
    - Generates descriptive commit messages from changed files and pushes to origin
#>
[CmdletBinding()]
param(
    [string]$RootDir = "F:\",
    [switch]$DryRun
)

$ErrorActionPreference = "Continue"
$PcDir = Join-Path $RootDir "pc"
$LogFile = Join-Path $PcDir "sync-github.log"
$ManifestPath = Join-Path $PcDir "repos.json"

function Write-Log([string]$msg) {
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$ts] $msg"
    Write-Host $line
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
}

function Ensure-DefaultGitignore([string]$repoPath) {
    $gi = Join-Path $repoPath ".gitignore"
    if (Test-Path $gi) { return }
    @"
node_modules/
.venv/
__pycache__/
*.pyc
.next/
dist/
build/
.env
.env.*
!.env.example
*.log
.DS_Store
Thumbs.db
"@ | Set-Content -Path $gi -Encoding UTF8
    Write-Log "  Created default .gitignore in $repoPath"
}

function Build-CommitMessage([string[]]$statusLines) {
    $added = @(); $modified = @(); $deleted = @()
    foreach ($line in $statusLines) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.Length -lt 4) { continue }
        $code = $line.Substring(0, 2).Trim()
        $file = $line.Substring(3).Trim().Trim('"')
        $leaf = Split-Path -Leaf $file
        switch -Regex ($code) {
            '^\?\?|^A' { $added += $leaf }
            '^D'       { $deleted += $leaf }
            default    { $modified += $leaf }
        }
    }
    $parts = @()
    if ($added.Count -gt 0)    { $parts += "add $($added.Count) ($((($added | Select-Object -First 3) -join ', ')))" }
    if ($modified.Count -gt 0) { $parts += "update $($modified.Count) ($((($modified | Select-Object -First 3) -join ', ')))" }
    if ($deleted.Count -gt 0)  { $parts += "remove $($deleted.Count) ($((($deleted | Select-Object -First 3) -join ', ')))" }
    $dateTag = Get-Date -Format "yyyy-MM-dd"
    if ($parts.Count -eq 0) { return "sync($dateTag): workspace update" }
    return "sync($dateTag): $($parts -join '; ')"
}

Write-Log "=== Starting F:\ GitHub Sync ==="

# 0. Pre-sync local configs & .env secrets into F:\pc and F:\secrets
$agSrc = Join-Path $env:USERPROFILE ".gemini\config"
$agDst = Join-Path $PcDir "antigravity-config"
if (Test-Path $agSrc) {
    foreach ($sub in @("rules", "skills")) {
        $s = Join-Path $agSrc $sub
        if (Test-Path $s) { robocopy $s (Join-Path $agDst $sub) /MIR /NFL /NDL /NJH /NJS /nc /ns /np | Out-Null }
    }
    foreach ($f in @("config.json", "mcp_config.json")) {
        $s = Join-Path $agSrc $f
        if (Test-Path $s) { Copy-Item $s (Join-Path $agDst $f) -Force }
    }
}

$dshSrc = Join-Path $env:USERPROFILE ".dsh\profiles"
$dshDst = Join-Path $PcDir "dsh-profiles"
if (Test-Path $dshSrc) {
    robocopy $dshSrc $dshDst /MIR /XD node_modules /NFL /NDL /NJH /NJS /nc /ns /np | Out-Null
}

$secretsDir = Join-Path $RootDir "secrets"
if (Test-Path $secretsDir) {
    foreach ($d in @("ai-router", "hermes-telegram-stack", "n8n-telegram-with-gemini")) {
        $envSrc = Join-Path $RootDir "docker\$d\.env"
        $envDstDir = Join-Path $secretsDir "docker\$d"
        if (Test-Path $envSrc) {
            New-Item -ItemType Directory -Force -Path $envDstDir | Out-Null
            Copy-Item $envSrc (Join-Path $envDstDir ".env") -Force
        }
    }
}

# Check GitHub CLI auth or Git Credential Manager token
$ghExe = if (Get-Command gh -ErrorAction SilentlyContinue) { "gh" } elseif (Test-Path "C:\Program Files\GitHub CLI\gh.exe") { "C:\Program Files\GitHub CLI\gh.exe" } else { $null }
$ghOk = $false
if ($ghExe) {
    & $ghExe auth status > $null 2>&1
    if ($LASTEXITCODE -eq 0) { $ghOk = $true }
}

function Get-GitToken {
    $lines = "protocol=https`nhost=github.com`n" | git credential fill 2>$null
    $pw = $lines | Where-Object { $_ -match '^password=' } | Select-Object -First 1
    if ($pw) { return $pw.Substring(9) }
    return $null
}

$gitToken = if (-not $ghOk) { Get-GitToken } else { $null }
if (-not $ghOk -and -not $gitToken) {
    Write-Log "WARNING: Neither gh CLI nor Git Credential Manager is authenticated. New repos cannot be auto-created."
}

function New-GitHubRepo([string]$owner, [string]$repoName, [bool]$isPrivate, [string]$localDir) {
    if ($ghOk) {
        $visFlag = if ($isPrivate) { "--private" } else { "--public" }
        & $ghExe repo create "$owner/$repoName" $visFlag --source=$localDir --remote=origin 2>&1 | Out-Null
        return (git -C $localDir remote get-url origin 2>$null)
    }
    if ($gitToken) {
        $body = @{ name = $repoName; private = $isPrivate } | ConvertTo-Json
        $headers = @{
            "Authorization" = "Bearer $gitToken"
            "Accept"        = "application/vnd.github+json"
            "User-Agent"    = "FDrive-Sync"
        }
        try {
            $res = Invoke-RestMethod -Method Post -Uri "https://api.github.com/user/repos" -Headers $headers -Body $body -ContentType "application/json"
            if ($res.clone_url) {
                git -C $localDir remote add origin $res.clone_url
                return $res.clone_url
            }
        } catch {
            # If repo already exists on GitHub, attach remote URL
            $fallbackUrl = "https://github.com/$owner/$repoName.git"
            Write-Log "  Repo create note for ${repoName}: $_"
            git -C $localDir remote add origin $fallbackUrl 2>$null
            return $fallbackUrl
        }
    }
    return $null
}

$Manifest = if (Test-Path $ManifestPath) { Get-Content $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
$ghUser = if ($Manifest -and $Manifest.github_user) { $Manifest.github_user } else { "jubayerkhan2-lab" }

# Build list of repo targets
$Targets = @(
    @{ Path = (Join-Path $RootDir "pc");              Name = "pc";           Private = $false; Group = "none" },
    @{ Path = (Join-Path $RootDir "pc\shared-brain"); Name = "shared-brain"; Private = $true;  Group = "pc_repos" },
    @{ Path = (Join-Path $RootDir "secrets");         Name = "secrets";      Private = $true;  Group = "none" }
)

foreach ($grp in @(@{ Dir = "docker"; Key = "docker_repos"; Priv = $true }, @{ Dir = "Projects"; Key = "project_repos"; Priv = $true })) {
    $parent = Join-Path $RootDir $grp.Dir
    if (Test-Path $parent) {
        Get-ChildItem -Path $parent -Directory | ForEach-Object {
            $Targets += @{
                Path    = $_.FullName
                Name    = $_.Name
                Private = $grp.Priv
                Group   = $grp.Key
                RelPath = "$($grp.Dir)/$($_.Name)"
            }
        }
    }
}

$manifestDirty = $false

foreach ($t in $Targets) {
    $dir = $t.Path
    $name = $t.Name
    if (-not (Test-Path $dir)) { continue }

    $gitDir = Join-Path $dir ".git"
    if (-not (Test-Path $gitDir)) {
        if ($DryRun) {
            Write-Log "[DRY-RUN] Would init & create GitHub repo '$ghUser/$name' for $dir"
            continue
        }
        Ensure-DefaultGitignore $dir
        git -C $dir init -b main | Out-Null
        Write-Log "Initialized git repo in $dir"
    }

    # Check remote
    $remote = (git -C $dir remote get-url origin 2>$null)
    if ($remote -and $remote -notmatch [regex]::Escape($ghUser)) {
        Write-Log "Skipping external repo ($name -> $remote)"
        continue
    }

    if (-not $remote) {
        if (-not $ghOk -and -not $gitToken) {
            Write-Log "Skipping '$name': no remote origin and no GitHub auth found."
            continue
        }
        if ($DryRun) {
            Write-Log "[DRY-RUN] Would create GitHub repo '$ghUser/$name' (private=$($t.Private))"
            continue
        }
        $remote = New-GitHubRepo $ghUser $name $t.Private $dir
        if ($remote) {
            Write-Log "Created GitHub repo: $remote"
            # Tag topic & link to GitHub Project (pc / docker / workspace)
            $projTitle = if ($t.Group -eq "docker_repos") { "docker" } elseif ($t.Group -eq "project_repos") { "workspace" } else { "pc" }
            if ($ghOk) {
                & $ghExe repo edit "$ghUser/$name" --add-topic $projTitle 2>&1 | Out-Null
                $projList = (& $ghExe project list --owner $ghUser --format json 2>$null | ConvertFrom-Json).projects
                $targetProj = $projList | Where-Object { $_.title -eq $projTitle } | Select-Object -First 1
                if ($targetProj) {
                    & $ghExe project link $targetProj.number --owner $ghUser --repo "$ghUser/$name" 2>&1 | Out-Null
                    & $ghExe project item-create $targetProj.number --owner $ghUser --title "$name" --body "Repo: $remote" 2>&1 | Out-Null
                    Write-Log "  Linked $name -> GitHub Project '$projTitle' (#$($targetProj.number))"
                }
            }
            # Add to repos.json if under docker/ or Projects/
            if ($Manifest -and ($t.Group -in @("docker_repos", "project_repos"))) {
                $existing = $Manifest.($t.Group) | Where-Object { $_.name -eq $name }
                if (-not $existing) {
                    $entry = [PSCustomObject]@{ name = $name; url = $remote; path = $t.RelPath }
                    $Manifest.($t.Group) = @($Manifest.($t.Group)) + $entry
                    $manifestDirty = $true
                }
            }
        }
    }

    # 1. Commit local changes first (if any)
    $status = git -C $dir status --porcelain
    $committedMsg = $null
    if ($status) {
        $msg = Build-CommitMessage $status
        if ($DryRun) {
            Write-Log "[DRY-RUN] [$name] Would commit: $msg"
        } else {
            git -C $dir add -A
            git -C $dir commit -m $msg | Out-Null
            $committedMsg = $msg
        }
    }

    # 2. Two-way sync: pull remote changes from GitHub (rebase), then push
    if (-not $DryRun) {
        $branch = (git -C $dir branch --show-current).Trim()
        if (-not $branch) { $branch = "main" }

        $hasRemoteBranch = git -C $dir ls-remote --heads origin $branch 2>$null
        if ($hasRemoteBranch) {
            $pullOut = git -C $dir pull --rebase --autostash origin $branch 2>&1
            if ($LASTEXITCODE -ne 0) {
                Write-Log "[$name] WARNING: pull --rebase conflict/issue; aborting rebase to keep local safe."
                git -C $dir rebase --abort 2>$null | Out-Null
                continue
            }
        }

        $ahead = (git -C $dir rev-list --count "origin/$branch..$branch" 2>$null)
        if ($committedMsg -or -not $hasRemoteBranch -or ($ahead -and [int]$ahead -gt 0)) {
            $pushOut = git -C $dir push -u origin $branch 2>&1
            if ($LASTEXITCODE -eq 0) {
                $note = if ($committedMsg) { $committedMsg } else { "pushed $ahead local commit(s)" }
                Write-Log "[$name] Synced (pull+push): $note"
            } else {
                Write-Log "[$name] ERROR pushing to $remote"
            }
        } else {
            Write-Log "[$name] In sync with GitHub."
        }
    }
}

# Clone any new repos created on GitHub that are not yet on F:\
$apiToken = if ($gitToken) { $gitToken } else { Get-GitToken }
if ($apiToken -and -not $DryRun) {
    try {
        $headers = @{
            "Authorization" = "Bearer $apiToken"
            "Accept"        = "application/vnd.github+json"
            "User-Agent"    = "FDrive-Sync"
        }
        $remoteRepos = Invoke-RestMethod -Uri "https://api.github.com/user/repos?per_page=100&affiliation=owner" -Headers $headers
        $knownNames = @($Targets | ForEach-Object { $_.Name })
        foreach ($rr in $remoteRepos) {
            if ($knownNames -notcontains $rr.name) {
                $dest = Join-Path $RootDir "Projects\$($rr.name)"
                if (-not (Test-Path $dest)) {
                    Write-Log "Found new GitHub repo '$($rr.name)' -> cloning into $dest"
                    git clone $rr.clone_url $dest 2>&1 | Out-Null
                    if ($Manifest) {
                        $entry = [PSCustomObject]@{ name = $rr.name; url = $rr.clone_url; path = "Projects/$($rr.name)" }
                        $Manifest.project_repos = @($Manifest.project_repos) + $entry
                        $manifestDirty = $true
                    }
                }
            }
        }
    } catch {
        Write-Log "WARNING: Could not check GitHub for new remote repos: $_"
    }
}

# Save repos.json if new repos were discovered & push pc repo
if ($manifestDirty -and $Manifest -and -not $DryRun) {
    $Manifest | ConvertTo-Json -Depth 10 | Set-Content -Path $ManifestPath -Encoding UTF8
    Write-Log "Updated repos.json with newly discovered repositories."
    git -C $PcDir add repos.json
    git -C $PcDir commit -m "sync($(Get-Date -Format 'yyyy-MM-dd')): register new repos in repos.json" | Out-Null
    git -C $PcDir push 2>&1 | Out-Null
}

Write-Log "=== Sync Finished ==="
