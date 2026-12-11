# Windows one-click environment setup, PowerShell counterpart of setup_zsh.sh.
#
# Usage (from this folder):
#   powershell -ExecutionPolicy Bypass -File .\setup_win.ps1
#
# Steps:
#   1. Execution policy (CurrentUser) so that the profile is allowed to load
#   2. scoop + buckets + apps listed in scoop.json
#   3. profile.ps1 -> $PROFILE (Windows PowerShell and PowerShell 7)
#   4. starship.toml / .condarc -> their user config locations, plus generated pip.ini and uv.toml
#   5. uv and uv tools
#   6. Monaco font (per user, no admin needed)
#
# The script is idempotent: fix a failed step and run it again.
# Keep this file ASCII-only: Windows PowerShell 5.1 reads BOM-less scripts in the ANSI code page.

#Requires -Version 5.1

function Write-Step($Message) {
    Write-Host ">>> $Message" -ForegroundColor Green
}

function Write-Warn($Message) {
    Write-Host "WARNING: $Message" -ForegroundColor Yellow
}

function Write-Err($Message) {
    Write-Host "ERROR: $Message" -ForegroundColor Red
}

# Copies one config file into place, keeping a timestamped backup of the existing one.
function Install-ConfigFile($Source, $Target) {
    if (-not (Test-Path $Source)) {
        Write-Warn "$Source not found, skipping."
        return
    }

    if (Test-Path $Target) {
        $Backup = "$Target.bak.$Stamp"
        Copy-Item $Target $Backup
        Write-Host "Backed up $Target to $Backup"
    }

    $Parent = Split-Path $Target -Parent
    if (-not (Test-Path $Parent)) {
        New-Item -ItemType Directory -Path $Parent -Force | Out-Null
    }

    Copy-Item $Source $Target -Force
    Write-Host "Installed $Source -> $Target"
}

# Writes config text into place, keeping a timestamped backup of the existing file.
function Write-ConfigFile($Target, $Content) {
    if (Test-Path $Target) {
        $Backup = "$Target.bak.$Stamp"
        Copy-Item $Target $Backup
        Write-Host "Backed up $Target to $Backup"
    }

    $Parent = Split-Path $Target -Parent
    if (-not (Test-Path $Parent)) {
        New-Item -ItemType Directory -Path $Parent -Force | Out-Null
    }

    Set-Content -Path $Target -Value $Content
    Write-Host "Generated $Target"
}

# 0. Pre-flight checks
# -------------------------------------------
$Failures = @()
$Stamp = Get-Date -Format 'yyyyMMddHHmmss'

Write-Step 'Starting the Windows setup script...'

if ($env:OS -ne 'Windows_NT') {
    Write-Err 'This script only runs on Windows.'
    exit 1
}

$RepoDir = $PSScriptRoot
if (-not $RepoDir) {
    Write-Err 'Run this script as a file: .\setup_win.ps1'
    exit 1
}

# Windows PowerShell 5.1 on older Windows does not negotiate TLS 1.2 by default
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

# 1. Execution policy
# -------------------------------------------
# 'Restricted' (the default on Windows) also blocks $PROFILE from loading.
$Policy = Get-ExecutionPolicy -Scope CurrentUser
if ($Policy -in @('Restricted', 'AllSigned', 'Undefined')) {
    Write-Step 'Setting execution policy (CurrentUser) to RemoteSigned...'
    try {
        Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction Stop
    } catch {
        Write-Warn "Could not set the execution policy: $($_.Exception.Message)"
    }
}

# 2. Install scoop (if not installed)
# -------------------------------------------
$ScoopDir = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $env:USERPROFILE 'scoop' }
$ScoopGlobalDir = if ($env:SCOOP_GLOBAL) { $env:SCOOP_GLOBAL } else { Join-Path $env:ProgramData 'scoop' }

if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    Write-Step 'Installing scoop...'
    Invoke-RestMethod https://get.scoop.sh | Invoke-Expression
}

if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    # The installer may have updated the persisted PATH only, patch the current session
    $env:PATH = "$(Join-Path $ScoopDir 'shims');$env:PATH"
}

if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    Write-Err 'scoop installation failed, cannot continue.'
    exit 1
}

# 3. Install git (scoop buckets are git clones)
# -------------------------------------------
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Step 'Installing git...'
    scoop install git | Out-Host
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Err 'git installation failed, cannot continue.'
    exit 1
}

# 4. Install buckets and apps from scoop.json
# -------------------------------------------
# scoop export writes UTF-16 from Windows PowerShell and UTF-8 from PowerShell 7
$Apps = @()
$ScoopJson = Join-Path $RepoDir 'config\scoop.json'
if (Test-Path $ScoopJson) {
    $Bytes = [IO.File]::ReadAllBytes($ScoopJson)
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) {
        $Apps = @(([Text.Encoding]::Unicode.GetString($Bytes) | ConvertFrom-Json).apps)
    } else {
        $Apps = @(([Text.Encoding]::UTF8.GetString($Bytes) | ConvertFrom-Json).apps)
    }
} else {
    Write-Warn 'scoop.json not found, skipping scoop buckets and apps.'
}

Write-Step 'Installing scoop buckets...'
$Buckets = @($Apps | Where-Object { $_.Source -and $_.Source -ne 'main' } | ForEach-Object { $_.Source } | Select-Object -Unique)
foreach ($Bucket in $Buckets) {
    if (Test-Path (Join-Path $ScoopDir "buckets\$Bucket")) {
        Write-Host "Bucket $Bucket already exists, skipping."
        continue
    }
    scoop bucket add $Bucket | Out-Host
}

Write-Step 'Installing scoop apps...'
# git is installed above, nodejs-lts conflicts with nodejs
$SkipApps = @('git', 'nodejs-lts')
foreach ($App in ($Apps | Where-Object { $SkipApps -notcontains $_.Name })) {
    $BaseDir = if ($App.Global) { $ScoopGlobalDir } else { $ScoopDir }

    if (Test-Path (Join-Path $BaseDir "apps\$($App.Name)")) {
        Write-Host "$($App.Name) is already installed, skipping."
        continue
    }

    Write-Host "Installing $($App.Name)..."
    $InstallArgs = @('install')
    if ($App.Global) { $InstallArgs += '-g' }
    $InstallArgs += $App.Name
    scoop @InstallArgs | Out-Host

    if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $BaseDir "apps\$($App.Name)"))) {
        $Failures += "scoop app $($App.Name)"
    }
}

# 5. Configure the PowerShell profile
# -------------------------------------------
Write-Step 'Configuring the PowerShell profile...'
$Documents = [Environment]::GetFolderPath('MyDocuments')
$Profiles = @(
    (Join-Path $Documents 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'),
    (Join-Path $Documents 'PowerShell\Microsoft.PowerShell_profile.ps1')
)
$ProfileSource = Join-Path $RepoDir 'scripts\profile.ps1'
foreach ($ProfilePath in $Profiles) {
    Install-ConfigFile $ProfileSource $ProfilePath
}

# The profile reads API keys from this file, create it empty when missing
$KeyFile = Join-Path $HOME '.ai.api_base_key'
if (-not (Test-Path $KeyFile)) {
    New-Item -ItemType File -Path $KeyFile | Out-Null
    Write-Host "Created $KeyFile, add OPENAI_API_BASE and OPENAI_API_KEY to it"
}

# profile.ps1 calls conda through ~\scoop, keep it correct when scoop lives elsewhere
$CondaExe = Join-Path $ScoopDir 'apps\miniconda3\current\Scripts\conda.exe'
if ((Test-Path $CondaExe) -and ($ScoopDir -ne (Join-Path $env:USERPROFILE 'scoop'))) {
    foreach ($ProfilePath in $Profiles) {
        (Get-Content $ProfilePath -Raw).Replace('~\scoop\', "$ScoopDir\") | Set-Content $ProfilePath -Encoding UTF8
    }
}

# 6. Copy the other config files
# -------------------------------------------
Write-Step 'Copying config files...'
Install-ConfigFile (Join-Path $RepoDir 'config\starship.toml') (Join-Path $HOME '.config\starship.toml')
Write-Step 'Generating pip and uv mirror configs...'
$PypiIndexUrl = 'https://mirrors.aliyun.com/pypi/simple'
$PypiIndexHost = ([Uri]$PypiIndexUrl).Host

Write-ConfigFile (Join-Path $env:APPDATA 'pip\pip.ini') @"
[global]
index-url = $PypiIndexUrl
[install]
trusted-host = $PypiIndexHost
"@

# uv does not read pip.ini, it needs its own uv.toml
Write-ConfigFile (Join-Path $env:APPDATA 'uv\uv.toml') @"
[[index]]
url = "$PypiIndexUrl"
default = true
"@
Install-ConfigFile (Join-Path $RepoDir 'config\.condarc') (Join-Path $HOME '.condarc')

# 7. Install uv and its tools
# -------------------------------------------
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
    Write-Step 'Installing uv...'
    Invoke-RestMethod https://astral.sh/uv/install.ps1 | Invoke-Expression
    $env:PATH = "$(Join-Path $HOME '.local\bin');$env:PATH"
}

if (Get-Command uv -ErrorAction SilentlyContinue) {
    foreach ($Tool in @('streamdown', 'pyzhihu-cli')) {
        Write-Host "Installing uv tool: $Tool"
        uv tool install $Tool
        if ($LASTEXITCODE -ne 0) { $Failures += "uv tool $Tool" }
    }
} else {
    Write-Warn 'uv installation failed, skipping uv tools.'
}

# 8. Install the Monaco font (per user, no admin needed)
# -------------------------------------------
$FontUrl = 'https://github.com/taodongl/monaco.ttf/raw/master/monaco.ttf'
$FontDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
$FontFile = Join-Path $FontDir 'monaco.ttf'

if (Test-Path $FontFile) {
    Write-Host 'Monaco font is already installed, skipping.'
} else {
    Write-Step 'Installing the Monaco font...'
    New-Item -ItemType Directory -Path $FontDir -Force | Out-Null
    try {
        Invoke-WebRequest -Uri $FontUrl -OutFile $FontFile -UseBasicParsing -ErrorAction Stop
    } catch {
        Write-Warn "Could not download the Monaco font: $($_.Exception.Message)"
        Remove-Item $FontFile -ErrorAction SilentlyContinue
    }
}

if (Test-Path $FontFile) {
    # A font is registered for the user by a value under this key, no copy to C:\Windows\Fonts needed
    $FontKey = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
    New-ItemProperty -Path $FontKey -Name 'Monaco (TrueType)' -Value $FontFile -PropertyType String -Force | Out-Null
    Write-Host "Installed the Monaco font to $FontFile"
}

# 9. Summary
# -------------------------------------------
Write-Host ''
Write-Host '======================================================' -ForegroundColor Green
if ($Failures.Count -eq 0) {
    Write-Host '   Setup finished, everything was installed.' -ForegroundColor Green
} else {
    Write-Host '   Setup finished, but these items failed:' -ForegroundColor Yellow
    foreach ($Item in $Failures) {
        Write-Host "     - $Item" -ForegroundColor Yellow
    }
    Write-Host '   Nonportable apps need an elevated shell: run this script as Administrator again.' -ForegroundColor Yellow
}
Write-Host '   Installed: scoop apps, profile.ps1, starship.toml, .condarc, uv tools, Monaco font' -ForegroundColor Green
Write-Host '   Generated: pip.ini, uv.toml' -ForegroundColor Green
Write-Host '======================================================' -ForegroundColor Green
Write-Host 'Restart the terminal, or run the following command, to load the new profile:' -ForegroundColor Yellow
Write-Host '    . $PROFILE'

if ($Failures.Count -ne 0) { exit 1 }
