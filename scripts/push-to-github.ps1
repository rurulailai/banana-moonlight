#Requires -Version 5.1
<#
Push this port to a GitHub repository and print the workflow URL.

RUN THIS IN A NORMAL POWERSHELL WINDOW (not the DeepSeek Harness shell).
Reason: the harness shell runs with a restricted token that cannot use Windows'
credential store, so every HTTPS handshake from there fails with
"没有可用于安全包的凭据" / "No credentials are available in the security package".
Your normal terminal does not have that restriction.

Usage:
  cd D:\移植\banana-moonlight
  .\scripts\push-to-github.ps1 -Repo https://github.com/<you>/banana-moonlight.git

Before running: create an EMPTY repository on github.com with that name
(no README, no .gitignore, no license - this script brings its own).

If your Clash does not use the system proxy (TUN mode), pass -Proxy '' to skip
the git proxy configuration.
#>
param(
	[Parameter(Mandatory = $true)]
	[string]$Repo,

	[string]$Proxy = 'http://127.0.0.1:7897',

	[string]$Message = 'Moonlight 6.2.0 port for BananaOS (RG DS / RG DS Plus)'
)

$ErrorActionPreference = 'Stop'

# 1. git present?
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) {
	throw @'
git is not installed.

Install Git for Windows from https://git-scm.com/download/win (default options
are fine), then open a NEW PowerShell window and run this script again.
'@
}

# 2. work inside the port directory (this script lives in scripts\)
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
Write-Host "port directory : $root"

# 3. proxy for git (lives next to the system proxy setting Clash wrote)
if ($Proxy) {
	git config --global http.proxy $Proxy
	git config --global https.proxy $Proxy
	Write-Host "git proxy      : $Proxy"
}
else {
	Write-Host "git proxy      : not set (-Proxy '')"
}

# 4. init first: `git config` without --global needs a repository to exist
if (-not (Test-Path (Join-Path $root '.git'))) {
	git init | Out-Null
	Write-Host 'git            : initialized'
}
git branch -M main | Out-Null

# 5. identity, but only if the user has none configured. Local to this repo,
#    so nothing global on their machine changes.
$name = git config --global user.name
$mail = git config --global user.email
if (-not $name -or -not $mail) {
	Write-Host 'git identity   : missing, setting a local one for this repository only'
	if (-not $name) { git config user.name  'BananaOS porter' }
	if (-not $mail) { git config user.email 'porter@example.invalid' }
}
else {
	Write-Host "git identity   : $name <$mail>"
}

# 6. commit, point at the remote, push
git add -A
git commit -m $Message --allow-empty | Out-Null
Write-Host 'git            : committed'

$existing = git remote
if ($existing -contains 'origin') { git remote remove origin }
git remote add origin $Repo

Write-Host 'git            : pushing (a browser window may open for GitHub login)'
git push -u origin main

# 7. what to click next
$slug = ($Repo -replace '\.git$', '') -replace '^https?://github\.com/', ''
$actions = "https://github.com/$slug/actions/workflows/build.yml"

Write-Host ''
Write-Host 'pushed. next steps:' -ForegroundColor Green
Write-Host "  1. open $actions"
Write-Host '  2. Run workflow -> mode=package, handheld=rgds  (~40-70 min cold)'
Write-Host '  3. download the artifact banana-moonlight-package-rgds'
Write-Host '  4. if the run fails, send me build.log / applied-config from that artifact'
