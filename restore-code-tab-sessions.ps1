<#
.SYNOPSIS
    Restore missing Claude Code sessions in the Claude Desktop "Code" tab on Windows.
    Supports Microsoft Store (MSIX) and Website (Win32) installations.
#>
[CmdletBinding()]
param(
    [switch]$ExistingCardsOnly,
    [string]$DestRoot,
    [string]$AccountUuid,
    [string]$OrganizationUuid,
    [switch]$IgnoreRunning,
    [switch]$NoBackup
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Host "== Claude Code -> Code-tab session restorer ==" -ForegroundColor Cyan

# 1. Ensure Claude Desktop is not running
if (-not $IgnoreRunning) {
    $running = Get-Process -Name 'Claude' -ErrorAction SilentlyContinue
    if ($running) {
        Write-Host "ERROR: Claude Desktop is currently running." -ForegroundColor Red
        Write-Host "Please quit Claude Desktop completely (including the system tray icon -> Quit) and re-run."
        exit 1
    }
}

# 2. Resolve target account & organization UUIDs
$claudeJsonPath = Join-Path $env:USERPROFILE '.claude.json'
if (-not $AccountUuid -or -not $OrganizationUuid) {
    if (-not (Test-Path $claudeJsonPath)) {
        Write-Host "ERROR: Could not find $claudeJsonPath and -AccountUuid/-OrganizationUuid were not provided." -ForegroundColor Red
        exit 1
    }
    $claudeJson = Get-Content $claudeJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $claudeJson.oauthAccount) {
        Write-Host "ERROR: No oauthAccount found in $claudeJsonPath." -ForegroundColor Red
        exit 1
    }
    if (-not $AccountUuid) { $AccountUuid = $claudeJson.oauthAccount.accountUuid }
    if (-not $OrganizationUuid) { $OrganizationUuid = $claudeJson.oauthAccount.organizationUuid }
}

Write-Host "Target account     : $AccountUuid"
Write-Host "Target organization: $OrganizationUuid"

# 3. Discover claude-code-sessions root folders across MSIX and Win32 layouts
function Get-SessionRoots {
    $roots = New-Object System.Collections.Generic.List[string]

    # Newer MSIX (Microsoft Store)
    $claudeData = Join-Path $env:LOCALAPPDATA 'Claude-Data'
    if (Test-Path $claudeData) {
        Get-ChildItem $claudeData -Directory -Filter 'claude_*' -ErrorAction SilentlyContinue | ForEach-Object {
            $candidate = Join-Path $_.FullName 'claude-code-sessions'
            if (Test-Path $candidate) { $roots.Add($candidate) }
        }
    }

    # Older MSIX (Packages)
    $packages = Join-Path $env:LOCALAPPDATA 'Packages'
    if (Test-Path $packages) {
        Get-ChildItem $packages -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue | ForEach-Object {
            $candidate = Join-Path $_.FullName 'LocalCache\Roaming\Claude\claude-code-sessions'
            if (Test-Path $candidate) { $roots.Add($candidate) }
        }
    }

    # Standard Win32 (Website installer)
    $win32 = Join-Path $env:APPDATA 'Claude\claude-code-sessions'
    if (Test-Path $win32) {
        $roots.Add($win32)
    }

    return $roots | Select-Object -Unique
}

$allRoots = @(Get-SessionRoots)
if ($DestRoot) {
    $targetRoot = $DestRoot
    if ($allRoots -notcontains $targetRoot) {
        $allRoots = @($allRoots) + @($targetRoot)
    }
} elseif ($allRoots.Count -gt 0) {
    # Prefer the root that already contains a folder for the target account, or the first discovered root
    $matchingRoot = $allRoots | Where-Object { Test-Path (Join-Path $_ $AccountUuid) } | Select-Object -First 1
    $targetRoot = if ($matchingRoot) { $matchingRoot } else { $allRoots[0] }
} else {
    Write-Host "ERROR: No claude-code-sessions folder found in LocalAppData or AppData." -ForegroundColor Red
    exit 1
}

$targetDir = Join-Path (Join-Path $targetRoot $AccountUuid) $OrganizationUuid
if (-not (Test-Path $targetDir)) {
    New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
}

Write-Host "Target card folder : $targetDir"

# 4. Back up existing target folder
if (-not $NoBackup) {
    $timestamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $backupDir = "$targetDir.bak.$timestamp"
    Copy-Item -Path $targetDir -Destination $backupDir -Recurse -Force
    Write-Host "Backed up index    : $backupDir" -ForegroundColor DarkGray
}

# 5. Copy missing local_*.json cards and update stale ones if a newer version exists in another account folder
$copiedCount = 0
$updatedCount = 0
$targetCards = @{}
Get-ChildItem $targetDir -Filter 'local_*.json' -File -ErrorAction SilentlyContinue | ForEach-Object {
    $targetCards[$_.Name] = $_
}

# Pick the newest source file per card name across all other account/org folders
$newestSourceCards = @{}
foreach ($root in $allRoots) {
    if (-not (Test-Path $root)) { continue }
    Get-ChildItem $root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $acctDir = $_
        Get-ChildItem $acctDir.FullName -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            $orgDir = $_
            if ($orgDir.FullName -eq $targetDir) { return }
            Get-ChildItem $orgDir.FullName -Filter 'local_*.json' -File -ErrorAction SilentlyContinue | ForEach-Object {
                if (-not $newestSourceCards.ContainsKey($_.Name) -or $_.LastWriteTime -gt $newestSourceCards[$_.Name].LastWriteTime) {
                    $newestSourceCards[$_.Name] = $_
                }
            }
        }
    }
}

foreach ($entry in $newestSourceCards.GetEnumerator()) {
    $name = $entry.Key
    $srcFile = $entry.Value
    $destPath = Join-Path $targetDir $name

    if (-not $targetCards.ContainsKey($name)) {
        Copy-Item -Path $srcFile.FullName -Destination $destPath
        $copiedCount++
    } elseif ($srcFile.LastWriteTime -gt $targetCards[$name].LastWriteTime) {
        Copy-Item -Path $srcFile.FullName -Destination $destPath -Force
        $updatedCount++
    }
}

Write-Host "Copied $copiedCount new card(s), updated $updatedCount existing card(s) from other account folders." -ForegroundColor Green

# 6. Optionally generate cards for CLI/VS Code .jsonl transcripts that have no card yet
$generatedCount = 0
if (-not $ExistingCardsOnly) {
    $linkedCliIds = @{}
    Get-ChildItem $targetDir -Filter 'local_*.json' -File -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            $card = Get-Content $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($card.cliSessionId) { $linkedCliIds[$card.cliSessionId] = $true }
        } catch {}
    }

    $projectsDir = Join-Path $env:USERPROFILE '.claude\projects'
    if (Test-Path $projectsDir) {
        Get-ChildItem $projectsDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            Get-ChildItem $_.FullName -Filter '*.jsonl' -File -ErrorAction SilentlyContinue | Where-Object {
                $_.Name -notlike 'agent-*.jsonl' -and $_.Name -ne 'journal.jsonl'
            } | ForEach-Object {
                $sessionId = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
                if ($linkedCliIds.ContainsKey($sessionId)) { return }

                $cwd = $null
                $title = $null
                $createdMs = [DateTimeOffset]::new($_.CreationTimeUtc).ToUnixTimeMilliseconds()
                $lastMs = [DateTimeOffset]::new($_.LastWriteTimeUtc).ToUnixTimeMilliseconds()

                foreach ($line in (Get-Content $_.FullName -Encoding UTF8 -TotalCount 25)) {
                    try {
                        $obj = $line | ConvertFrom-Json
                        if (-not $cwd -and $obj.cwd) { $cwd = $obj.cwd }
                        if (-not $title -and $obj.aiTitle) { $title = $obj.aiTitle }
                    } catch {}
                }

                if (-not $title) { $title = "Restored session ($sessionId)" }
                if (-not $cwd) { $cwd = $env:USERPROFILE }

                $newCardId = "local_" + [guid]::NewGuid().ToString()
                $cardObj = [ordered]@{
                    sessionId       = $newCardId
                    cliSessionId    = $sessionId
                    cwd             = $cwd
                    originCwd       = $cwd
                    createdAt       = $createdMs
                    lastActivityAt  = $lastMs
                    lastFocusedAt   = $lastMs
                    title           = $title
                    titleSource     = 'aiTitle'
                    isArchived      = $false
                }

                $jsonOut = $cardObj | ConvertTo-Json -Depth 5
                $outPath = Join-Path $targetDir "$newCardId.json"
                [System.IO.File]::WriteAllText($outPath, $jsonOut, [System.Text.UTF8Encoding]::new($false))
                $linkedCliIds[$sessionId] = $true
                $generatedCount++
            }
        }
    }
    Write-Host "Generated $generatedCount card(s) from unindexed transcripts." -ForegroundColor Green
} else {
    Write-Host "-ExistingCardsOnly set: skipped transcript scan." -ForegroundColor DarkGray
}

$totalCards = @(Get-ChildItem $targetDir -Filter 'local_*.json' -File -ErrorAction SilentlyContinue).Count
Write-Host "DONE. Target account's Code tab now has $totalCards session card(s)." -ForegroundColor Cyan
Write-Host "Reopen Claude Desktop and check the Code tab."
