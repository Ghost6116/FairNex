<#
.SYNOPSIS
  Installs the command-line tools FairNex needs on Windows: Git long paths, Scoop, jq, Node.js,
  the Supabase CLI and the Flutter SDK (which includes Dart).

.DESCRIPTION
  Safe to run more than once: anything already installed is skipped.
  Run it as your normal Windows user, NOT as administrator.

  From Git Bash, in the repo root:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/windows/install-tools.ps1
  From PowerShell, in the repo root:
    powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\windows\install-tools.ps1

  What it changes on your computer:
    - Git global setting core.longpaths = true
    - PowerShell execution policy for your user only: RemoteSigned (Scoop needs it)
    - Scoop in your user folder, plus jq, Node.js and the Supabase CLI through Scoop
    - Flutter in C:\dev\flutter (change with -FlutterDir), in the version pubspec.yaml asks for
    - Your user PATH: adds the Scoop shims folder and Flutter's bin folder
  It installs nothing that needs administrator rights. Android Studio is a separate owner step:
  see docs/SETUP_WINDOWS.md.
#>

param(
  [string]$FlutterDir = 'C:\dev\flutter'
)

$ErrorActionPreference = 'Stop'

function Write-Step([string]$Title) {
  Write-Host ''
  Write-Host "== $Title" -ForegroundColor Cyan
}

function Test-Tool([string]$Name) {
  return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Add-ToUserPath([string]$Dir) {
  $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
  if ($null -eq $userPath) { $userPath = '' }
  $parts = @($userPath.Split(';') | Where-Object { $_ -ne '' })
  if ($parts -notcontains $Dir) {
    [Environment]::SetEnvironmentVariable('Path', (($parts + $Dir) -join ';'), 'User')
    Write-Host "  Added $Dir to your user PATH."
  }
  if (@($env:Path.Split(';')) -notcontains $Dir) {
    $env:Path = "$env:Path;$Dir"
  }
}

# Scoop refuses to install as administrator, and nothing here needs it.
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Write-Host 'Please run this script as your normal user, not as administrator.' -ForegroundColor Red
  exit 1
}

Write-Step '1/5 Git long paths'
if (-not (Test-Tool 'git')) {
  Write-Host '  Git is missing. Install Git for Windows first, then run this again.' -ForegroundColor Red
  exit 1
}
git config --global core.longpaths true
Write-Host '  core.longpaths = true'

Write-Step '2/5 Scoop (package manager for your user account)'
if (Test-Tool 'scoop') {
  Write-Host '  Already installed.'
} else {
  try {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
  } catch {
    Write-Host "  Could not set the execution policy: $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host '  If this PC is managed by an organisation, ask its admin. Continuing.' -ForegroundColor Yellow
  }
  Invoke-RestMethod -Uri 'https://get.scoop.sh' | Invoke-Expression
  Add-ToUserPath (Join-Path $env:USERPROFILE 'scoop\shims')
}

Write-Step '3/5 jq (the Claude Code hooks need it) and Node.js (runs the money tests as JavaScript)'
foreach ($tool in @(@('jq', 'jq'), @('node', 'nodejs-lts'))) {
  if (Test-Tool $tool[0]) {
    Write-Host "  $($tool[0]) is already installed."
  } else {
    scoop install $tool[1]
  }
}

Write-Step '4/5 Supabase CLI'
if (Test-Tool 'supabase') {
  Write-Host '  Already installed.'
} else {
  $bucketNames = @(scoop bucket list | ForEach-Object { $_.Name })
  if ($bucketNames -notcontains 'supabase') {
    scoop bucket add supabase 'https://github.com/supabase/scoop-bucket.git'
  }
  scoop install supabase
}

Write-Step '5/5 Flutter SDK (includes Dart)'
# Flutter refuses to run in this repo with any other version than the one in pubspec.yaml.
$pubspec = Join-Path $PSScriptRoot '..\..\pubspec.yaml'
$flutterVersion = (Select-String -Path $pubspec -Pattern '^\s+flutter:\s*(\d+\.\d+\.\d+)').Matches[0].Groups[1].Value
if (Test-Tool 'flutter') {
  Write-Host '  Already installed.'
} else {
  $flutterBat = Join-Path $FlutterDir 'bin\flutter.bat'
  if (Test-Path $flutterBat) {
    Write-Host "  Found Flutter in $FlutterDir."
  } elseif (Test-Path $FlutterDir) {
    Write-Host "  $FlutterDir exists but has no Flutter in it. Move or delete that folder, then run again." -ForegroundColor Red
    exit 1
  } else {
    New-Item -ItemType Directory -Force -Path (Split-Path $FlutterDir -Parent) | Out-Null
    Write-Host "  Downloading Flutter $flutterVersion into $FlutterDir. This takes several minutes."
    git clone -b stable https://github.com/flutter/flutter.git $FlutterDir
    git -C $FlutterDir checkout --quiet $flutterVersion
  }
  Add-ToUserPath (Join-Path $FlutterDir 'bin')
}

Write-Step 'Check'
Write-Host '  The first Flutter run downloads the Dart SDK, so it can take a few minutes.'
foreach ($tool in @('flutter', 'dart', 'jq', 'node', 'supabase')) {
  if (Test-Tool $tool) {
    Write-Host "  $tool : " -NoNewline
    & $tool --version
  } else {
    Write-Host "  $tool : NOT FOUND" -ForegroundColor Red
  }
}

Write-Host ''
Write-Host 'Done. Next steps (see docs/SETUP_WINDOWS.md):' -ForegroundColor Green
Write-Host '  1. OWNER: install Android Studio and open it once.'
Write-Host '  2. OWNER: fully quit VS Code and reopen it, so every terminal sees the new PATH.'
Write-Host '  3. In Git Bash: bash scripts/bootstrap.sh  then  flutter doctor'
