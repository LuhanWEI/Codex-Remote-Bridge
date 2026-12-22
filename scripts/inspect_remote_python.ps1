Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$configPath = Join-Path $projectRoot "config/config.local.json"
if (-not (Test-Path -LiteralPath $configPath)) {
    throw "Missing config/config.local.json. Copy config/config.example.json and fill in private local values."
}

$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
$sshKeyPath = [string]$config.ssh_key_path
if (-not [System.IO.Path]::IsPathRooted($sshKeyPath)) {
    $sshKeyPath = Join-Path $projectRoot $sshKeyPath
}
$remote = "$($config.remote_user)@$($config.remote_host)"
$remotePython = [string]$config.remote_python_command
$targetDir = [string]$config.remote_target_dir

function ConvertTo-SingleQuoted {
    param([string]$Value)
    return "'" + $Value.Replace("'", "''") + "'"
}

$remoteCommand = @"
`$ProgressPreference = 'SilentlyContinue'
hostname
& $(ConvertTo-SingleQuoted $remotePython) --version
Set-Location -LiteralPath $(ConvertTo-SingleQuoted $targetDir) -ErrorAction Stop
Write-Output "CURRENT_REMOTE_WORKING_DIRECTORY=`$((Get-Location).Path)"
Get-ChildItem -LiteralPath . -Filter '*.py' -File | Select-Object -ExpandProperty Name
"@

# Encoding the script avoids nested quoting across the local shell, ssh, and
# the remote shell, which may be cmd.exe or PowerShell.
$encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($remoteCommand))
$bridgeCommand = "ssh -i $(ConvertTo-SingleQuoted $sshKeyPath) $remote powershell -NoProfile -EncodedCommand $encodedCommand"

& (Join-Path $projectRoot "bridge/submit_request.ps1") -Command $bridgeCommand -TimeoutSeconds 120
