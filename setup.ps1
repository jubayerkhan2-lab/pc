<#
.SYNOPSIS
    Interactive, pausable, and resumable PC bootstrapper.
    Order:
      1. Base tools (Git, gh, Python) & GitHub auth
      2. Antigravity install
      3. Temporary PC AI Router (Python on port 4100)
      4. DeepSeek Harness (PC app + .dsh profiles) & Codvian extension (-> AI Router :4100)
      5. Memory, Skills & Rules (shared-brain + antigravity-config)
      6. Docker Desktop install & start
      7. Handoff: stop PC AI Router -> start Docker AI Router (port 4100)
      8. Telegram Bot first, then Hermes (nousresearch/hermes-agent) in Docker
      9. Rest of Docker (n8n-telegram-with-gemini + volume restore)
      10. Clone Projects into <RootDir>\Projects
#>
[CmdletBinding()]
param(
    [string]$RootDir = (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
)

$ErrorActionPreference = "Stop"
$PcDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $RootDir) { $RootDir = "F:\" }
$DockerDir = Join-Path $RootDir "docker"
$ProjectsDir = Join-Path $RootDir "Projects"
$ManifestPath = Join-Path $PcDir "repos.json"
$StatePath = Join-Path $PcDir ".setup-state.json"

$Manifest = Get-Content $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json

# --- State helpers (for pause / resume) ---
function Load-State {
    if (Test-Path $StatePath) {
        return (Get-Content $StatePath -Raw | ConvertFrom-Json)
    }
    return [PSCustomObject]@{ completed = @(); pc_router_pid = $null }
}

function Save-State($state) {
    $state | ConvertTo-Json -Depth 5 | Set-Content -Path $StatePath -Encoding UTF8
}

function Mark-Done($state, [string]$stepId) {
    if ($state.completed -notcontains $stepId) {
        $state.completed = @($state.completed) + $stepId
        Save-State $state
    }
}

function Ensure-Repo($url, $destPath) {
    if (Test-Path (Join-Path $destPath ".git")) {
        Write-Host "  [OK] Already cloned: $destPath" -ForegroundColor DarkGreen
        return
    }
    $parent = Split-Path -Parent $destPath
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    Write-Host "  Cloning $url -> $destPath" -ForegroundColor Yellow
    git clone $url $destPath
    if ($LASTEXITCODE -ne 0) { throw "Failed to clone $url" }
}

function Ask-Action([string]$title, [bool]$alreadyDone) {
    $tag = if ($alreadyDone) { " [ALREADY DONE]" } else { "" }
    while ($true) {
        $ans = Read-Host "`n[$title]$tag -> (R)un / (S)kip / (P)ause & Exit [default: R]"
        if ([string]::IsNullOrWhiteSpace($ans)) { $ans = "R" }
        switch ($ans.Trim().ToUpper()) {
            "R" { return "RUN" }
            "S" { return "SKIP" }
            "P" { return "PAUSE" }
            default { Write-Host "Please enter R, S, or P." -ForegroundColor DarkYellow }
        }
    }
}

# --- Step definitions ---
$Steps = @(
    @{ Id = "base_tools";      Label = "1. Base Tools (Git, GitHub CLI, Python) & GitHub Login"; Default = $true },
    @{ Id = "antigravity";     Label = "2. Antigravity Install"; Default = $true },
    @{ Id = "pc_ai_router";    Label = "3. Start Temporary PC AI Router (Python :4100)"; Default = $true },
    @{ Id = "dsh_codvian";     Label = "4. DeepSeek Harness (PC App) & Codvian Extension (-> AI Router :4100)"; Default = $true },
    @{ Id = "memory_skills";   Label = "5. Load Memory, Skills & Rules (shared-brain + Antigravity Config)"; Default = $true },
    @{ Id = "docker_install";  Label = "6. Docker Desktop Install & Wait for Daemon"; Default = $true },
    @{ Id = "docker_router";   Label = "7. Handoff: Stop PC AI Router -> Start Docker AI Router (:4100)"; Default = $true },
    @{ Id = "telegram_hermes"; Label = "8. Start Telegram Bot, then Hermes in Docker"; Default = $true },
    @{ Id = "docker_rest";     Label = "9. Start Rest of Docker (n8n, Postgres, SearXNG) + Restore Volumes"; Default = $true },
    @{ Id = "projects";        Label = "10. Clone All Projects into $ProjectsDir"; Default = $true },
    @{ Id = "daily_sync";      Label = "11. Register Daily 4:00 AM GitHub Sync Task"; Default = $true }
)

Clear-Host
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  PC & Workspace Bootstrapper (Root: $RootDir)" -ForegroundColor Cyan
Write-Host "  Pause anytime with [P] or Ctrl+C; re-run to resume." -ForegroundColor DarkCyan
Write-Host "============================================================`n" -ForegroundColor Cyan

$State = Load-State

# --- Initial checklist: ask user what to include / exclude ---
Write-Host "Select what you want to INCLUDE (Y) or SKIP (N) in this run:" -ForegroundColor White
$Selected = @{}
foreach ($s in $Steps) {
    $doneMark = if ($State.completed -contains $s.Id) { " (done previously)" } else { "" }
    $in = Read-Host "  Include $($s.Label)$doneMark ? [Y/n]"
    $Selected[$s.Id] = ([string]::IsNullOrWhiteSpace($in) -or $in.Trim().ToUpper() -eq "Y")
}

Write-Host "`nStarting selected steps..." -ForegroundColor Green

foreach ($s in $Steps) {
    if (-not $Selected[$s.Id]) {
        Write-Host "Skipping (excluded): $($s.Label)" -ForegroundColor DarkGray
        continue
    }

    $isDone = $State.completed -contains $s.Id
    $action = Ask-Action $s.Label $isDone
    if ($action -eq "PAUSE") {
        Write-Host "`nPaused cleanly. Run .\setup.ps1 again anytime to resume." -ForegroundColor Yellow
        exit 0
    }
    if ($action -eq "SKIP") {
        continue
    }

    switch ($s.Id) {
        "base_tools" {
            if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
                winget install --id Git.Git -e --source winget
            }
            else { Write-Host "  [OK] Git installed" -ForegroundColor Green }

            if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
                winget install --id GitHub.cli -e --source winget
            }
            else { Write-Host "  [OK] GitHub CLI installed" -ForegroundColor Green }

            if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
                winget install --id Python.Python.3.12 -e --source winget
            }
            else { Write-Host "  [OK] Python installed" -ForegroundColor Green }

            gh auth status 2>$null
            if ($LASTEXITCODE -ne 0) {
                Write-Host "  Please sign in to GitHub CLI:" -ForegroundColor Yellow
                gh auth login
            }
            Mark-Done $State $s.Id
        }

        "antigravity" {
            if (-not (Get-Command antigravity -ErrorAction SilentlyContinue)) {
                Write-Host "  Installing Antigravity (or download from https://antigravity.google)..." -ForegroundColor Yellow
                winget install --id Google.Antigravity -e --source winget 2>$null
            }
            else {
                Write-Host "  [OK] Antigravity found" -ForegroundColor Green
            }
            Mark-Done $State $s.Id
        }

        "pc_ai_router" {
            $routerRepo = $Manifest.docker_repos | Where-Object { $_.name -eq "ai-router" }
            $routerDir = Join-Path $RootDir $routerRepo.path
            Ensure-Repo $routerRepo.url $routerDir

            # Apply private secrets (.env) if missing
            if (-not (Test-Path (Join-Path $routerDir ".env"))) {
                $secretsDir = Join-Path $RootDir "secrets"
                if (-not (Test-Path (Join-Path $secretsDir "apply-secrets.ps1"))) {
                    Ensure-Repo "https://github.com/jubayerkhan2-lab/secrets.git" $secretsDir
                }
                $applyScript = Join-Path $secretsDir "apply-secrets.ps1"
                if (Test-Path $applyScript) {
                    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $applyScript -RootDir $RootDir
                }
            }

            # Check if port 4100 is already listening
            $listening = Get-NetTCPConnection -LocalPort 4100 -State Listen -ErrorAction SilentlyContinue
            if ($listening) {
                Write-Host "  [OK] Port 4100 is already active." -ForegroundColor Green
            }
            else {
                $venvDir = Join-Path $routerDir ".venv"
                if (-not (Test-Path $venvDir)) {
                    Write-Host "  Creating Python venv for temporary PC AI Router..." -ForegroundColor Yellow
                    python -m venv $venvDir
                }
                $py = Join-Path $venvDir "Scripts\python.exe"
                & $py -m pip install -q -r (Join-Path $routerDir "requirements.txt")
                if (-not (Test-Path (Join-Path $routerDir ".env"))) {
                    Write-Host "  [!] Missing $routerDir\.env — please place your .env file before using API keys." -ForegroundColor Red
                }
                $proc = Start-Process -FilePath $py -ArgumentList "-m uvicorn main:app --host 0.0.0.0 --port 4100" `
                    -WorkingDirectory $routerDir -PassThru -WindowStyle Minimized
                $State.pc_router_pid = $proc.Id
                Save-State $State
                Write-Host "  [OK] Temporary PC AI Router started on http://localhost:4100 (PID $($proc.Id))" -ForegroundColor Green
            }
            Mark-Done $State $s.Id
        }

        "dsh_codvian" {
            # 1. Restore DeepSeek Harness profiles (~/.dsh/profiles)
            $dshBackup = Join-Path $PcDir "dsh-profiles"
            $dshTarget = Join-Path $env:USERPROFILE ".dsh\profiles"
            if (Test-Path $dshBackup) {
                New-Item -ItemType Directory -Force -Path $dshTarget | Out-Null
                robocopy $dshBackup $dshTarget /E /NFL /NDL /NJH /NJS /nc /ns /np | Out-Null
                Write-Host "  [OK] DeepSeek Harness profiles restored to $dshTarget" -ForegroundColor Green
            }
            $dshExe = Join-Path $env:LOCALAPPDATA "Programs\DeepSeek Harness\DeepSeek Harness.exe"
            if (-not (Test-Path $dshExe)) {
                Write-Host "  [!] DeepSeek Harness not installed yet. Download latest release from GitHub/internet." -ForegroundColor Yellow
            }
            else {
                Write-Host "  [OK] DeepSeek Harness found" -ForegroundColor Green
            }

            # 2. Install Codvian & Antigravity extensions
            $agCmd = Get-Command antigravity -ErrorAction SilentlyContinue
            if ($agCmd) {
                foreach ($ext in $Manifest.extensions) {
                    Write-Host "  Installing extension: $ext" -ForegroundColor Yellow
                    & antigravity --install-extension $ext 2>$null
                }
            }
            else {
                Write-Host "  [!] 'antigravity' CLI not in PATH; install Codvian (codvian.codvian-vscode) from Extensions UI." -ForegroundColor Yellow
            }
            Write-Host "  [INFO] DeepSeek Harness & Codvian both point to AI Router: http://localhost:4100/v1" -ForegroundColor Cyan
            Mark-Done $State $s.Id
        }

        "memory_skills" {
            foreach ($r in $Manifest.pc_repos) {
                Ensure-Repo $r.url (Join-Path $RootDir $r.path)
            }

            $agBackup = Join-Path $PcDir "antigravity-config"
            $agTarget = Join-Path $env:USERPROFILE ".gemini\config"
            if (Test-Path $agBackup) {
                New-Item -ItemType Directory -Force -Path $agTarget | Out-Null
                robocopy $agBackup $agTarget /E /NFL /NDL /NJH /NJS /nc /ns /np | Out-Null
                Write-Host "  [OK] Antigravity skills, rules & config restored to $agTarget" -ForegroundColor Green
            }

            $sbSkills = Join-Path $RootDir "pc\shared-brain\skills"
            $agSkills = Join-Path $agTarget "skills"
            if (Test-Path $sbSkills) {
                New-Item -ItemType Directory -Force -Path $agSkills | Out-Null
                Get-ChildItem $sbSkills -Directory | ForEach-Object {
                    $linkDst = Join-Path $agSkills $_.Name
                    if (-not (Test-Path $linkDst)) {
                        Copy-Item $_.FullName $linkDst -Recurse -Force
                    }
                }
                Write-Host "  [OK] shared-brain memory & skills loaded." -ForegroundColor Green
            }

            $mcpFile = Join-Path $agTarget "mcp_config.json"
            $sbMcpPy = Join-Path $RootDir "pc\shared-brain\shared_brain_mcp.py"
            if ((Test-Path $mcpFile) -and (Test-Path $sbMcpPy)) {
                $mcpJson = Get-Content $mcpFile -Raw | ConvertFrom-Json
                if ($mcpJson.mcpServers.'shared-brain') {
                    $mcpJson.mcpServers.'shared-brain'.args = @($sbMcpPy)
                    $mcpJson | ConvertTo-Json -Depth 10 | Set-Content $mcpFile -Encoding UTF8
                    Write-Host "  [OK] mcp_config.json updated to $sbMcpPy" -ForegroundColor Green
                }
            }
            Mark-Done $State $s.Id
        }

        "docker_install" {
            if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
                Write-Host "  Installing Docker Desktop via winget..." -ForegroundColor Yellow
                winget install --id Docker.DockerDesktop -e --source winget
            }
            docker info > $null 2>&1
            while ($LASTEXITCODE -ne 0) {
                Write-Host "  Waiting for Docker Desktop daemon... Start Docker Desktop if not running." -ForegroundColor Yellow
                Start-Sleep -Seconds 5
                docker info > $null 2>&1
            }
            Write-Host "  [OK] Docker Desktop is running." -ForegroundColor Green
            Mark-Done $State $s.Id
        }

        "docker_router" {
            # Stop temporary PC AI Router before starting Docker AI Router on :4100
            if ($State.pc_router_pid) {
                $p = Get-Process -Id $State.pc_router_pid -ErrorAction SilentlyContinue
                if ($p) {
                    Write-Host "  Stopping temporary PC AI Router (PID $($State.pc_router_pid))..." -ForegroundColor Yellow
                    Stop-Process -Id $State.pc_router_pid -Force
                }
                $State.pc_router_pid = $null
                Save-State $State
            }

            $routerRepo = $Manifest.docker_repos | Where-Object { $_.name -eq "ai-router" }
            $routerDir = Join-Path $RootDir $routerRepo.path
            Ensure-Repo $routerRepo.url $routerDir

            # Apply private secrets (.env) if missing
            if (-not (Test-Path (Join-Path $routerDir ".env"))) {
                $secretsDir = Join-Path $RootDir "secrets"
                if (-not (Test-Path (Join-Path $secretsDir "apply-secrets.ps1"))) {
                    Ensure-Repo "https://github.com/jubayerkhan2-lab/secrets.git" $secretsDir
                }
                $applyScript = Join-Path $secretsDir "apply-secrets.ps1"
                if (Test-Path $applyScript) {
                    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $applyScript -RootDir $RootDir
                }
            }
            Push-Location $routerDir
            try {
                docker compose up -d --build
            }
            finally { Pop-Location }
            Write-Host "  [OK] Docker AI Router is now running on :4100 (Codvian & Hermes stay connected)." -ForegroundColor Green
            Mark-Done $State $s.Id
        }

        "telegram_hermes" {
            $hermesRepo = $Manifest.docker_repos | Where-Object { $_.name -eq "hermes-telegram-stack" }
            $hermesDir = Join-Path $RootDir $hermesRepo.path
            Ensure-Repo $hermesRepo.url $hermesDir
            $setupScript = Join-Path $hermesDir "setup.ps1"
            if (Test-Path $setupScript) {
                & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $setupScript
            }
            else {
                Push-Location $hermesDir
                try {
                    Write-Host "  Starting Telegram Bot first..." -ForegroundColor Yellow
                    docker compose up -d --build telegram-model-bot
                    Write-Host "  Starting Hermes (DeepSeek)..." -ForegroundColor Yellow
                    docker compose up -d --build hermes
                } finally { Pop-Location }
            }
            Mark-Done $State $s.Id
        }

        "docker_rest" {
            $n8nRepo = $Manifest.docker_repos | Where-Object { $_.name -eq "n8n-telegram-with-gemini" }
            $n8nDir = Join-Path $RootDir $n8nRepo.path
            Ensure-Repo $n8nRepo.url $n8nDir
            Push-Location $n8nDir
            try {
                docker compose up -d --build
            }
            finally { Pop-Location }
            Mark-Done $State $s.Id
        }

        "projects" {
            New-Item -ItemType Directory -Force -Path $ProjectsDir | Out-Null
            foreach ($p in $Manifest.project_repos) {
                Ensure-Repo $p.url (Join-Path $RootDir $p.path)
            }
            Mark-Done $State $s.Id
        }

        "daily_sync" {
            $regScript = Join-Path $PcDir "register-sync-task.ps1"
            if (Test-Path $regScript) {
                & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $regScript
            }
            Mark-Done $State $s.Id
        }
    }
}

Write-Host "`n=== Bootstrap Complete! ===" -ForegroundColor Green
