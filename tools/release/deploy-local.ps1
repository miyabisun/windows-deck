param(
    [string]$SourceExe = '',
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\windows-deck'),
    [switch]$Build,
    [switch]$CheckUpdate
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

function Get-ReportedVersion {
    param([Parameter(Mandatory = $true)][string]$ExePath)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ExePath
    $psi.Arguments = '--version'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    try {
        $stdout = $proc.StandardOutput.ReadToEnd()
        if (-not $proc.WaitForExit(15000)) {
            $proc.Kill()
            throw "--version timed out for $ExePath"
        }
        $text = $stdout.Trim()
        if ($proc.ExitCode -ne 0 -or $text -notmatch '^windows-deck \d+\.\d+\.\d+$') {
            throw "Unexpected --version output from ${ExePath}: '$text' (exit $($proc.ExitCode))"
        }
        return $text
    }
    finally {
        $proc.Dispose()
    }
}

function Start-DetachedResident {
    param([Parameter(Mandatory = $true)][string]$ExePath)
    # Delegate launch through explorer.exe so the resident panel runs under the desktop
    # shell instead of inheriting the caller's Job Object.
    Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList "`"$ExePath`""
}

function Wait-ForRunningPanel {
    param([int]$TimeoutSeconds = 10)
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $procs = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
        if ($procs.Count -gt 0) {
            return $procs
        }
        Start-Sleep -Milliseconds 250
    }
    return @()
}

function Stop-RunningPanels {
    param([int]$TimeoutSeconds = 10)
    $running = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
    if ($running.Count -eq 0) {
        return
    }
    foreach ($proc in $running) {
        Stop-Process -Id $proc.Id -ErrorAction SilentlyContinue
    }
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $still = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
        if ($still.Count -eq 0) {
            return
        }
        Start-Sleep -Milliseconds 200
    }
    $remaining = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
    foreach ($proc in $remaining) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Milliseconds 300
}

function Remove-FileWithRetry {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [int]$Retries = 20
    )
    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }
    for ($i = 0; $i -lt $Retries; $i++) {
        try {
            Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
            return
        }
        catch {
            Start-Sleep -Milliseconds 250
        }
    }
    throw "Could not remove $Path"
}

Push-Location $repoRoot
try {
    if ($Build) {
        & cargo build --release --locked
        if ($LASTEXITCODE -ne 0) {
            throw 'cargo build --release --locked failed'
        }
    }

    if ([string]::IsNullOrWhiteSpace($SourceExe)) {
        $SourceExe = Join-Path $repoRoot 'target\release\windows-deck.exe'
    }
    if (-not (Test-Path -LiteralPath $SourceExe)) {
        throw "Source executable not found: $SourceExe"
    }

    $sourceVersion = Get-ReportedVersion -ExePath $SourceExe
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

    $destExe = Join-Path $InstallDir 'windows-deck.exe'
    $stagedExe = "$destExe.new"
    $oldExe = "$destExe.old"

    Copy-Item -LiteralPath $SourceExe -Destination $stagedExe -Force
    try {
        $stagedVersion = Get-ReportedVersion -ExePath $stagedExe
        if ($stagedVersion -ne $sourceVersion) {
            throw "Staged version mismatch: got '$stagedVersion', expected '$sourceVersion'"
        }
    }
    catch {
        Remove-Item -LiteralPath $stagedExe -Force -ErrorAction SilentlyContinue
        throw
    }

    Stop-RunningPanels
    Remove-FileWithRetry -Path $oldExe

    $hadPrevious = Test-Path -LiteralPath $destExe
    if ($hadPrevious) {
        Move-Item -LiteralPath $destExe -Destination $oldExe -Force
    }

    try {
        Move-Item -LiteralPath $stagedExe -Destination $destExe -Force
    }
    catch {
        if ($hadPrevious -and (Test-Path -LiteralPath $oldExe)) {
            Move-Item -LiteralPath $oldExe -Destination $destExe -Force
        }
        Remove-Item -LiteralPath $stagedExe -Force -ErrorAction SilentlyContinue
        throw
    }

    Start-DetachedResident -ExePath $destExe
    $started = @(Wait-ForRunningPanel -TimeoutSeconds 10)
    if ($started.Count -eq 0) {
        if ($hadPrevious -and (Test-Path -LiteralPath $oldExe)) {
            Remove-FileWithRetry -Path $destExe
            Move-Item -LiteralPath $oldExe -Destination $destExe -Force
            Start-DetachedResident -ExePath $destExe
        }
        throw 'New windows-deck process did not start; rolled back to previous executable.'
    }

    Remove-FileWithRetry -Path $oldExe

    $installedVersion = Get-ReportedVersion -ExePath $destExe
    if ($installedVersion -ne $sourceVersion) {
        throw "Installed version mismatch: got '$installedVersion', expected '$sourceVersion'"
    }

    $pids = ($started | ForEach-Object { $_.Id }) -join ', '
    Write-Host "Deployed $installedVersion to $destExe (PID: $pids)"

    if ($CheckUpdate) {
        & $destExe --check-update | Out-Null
        Write-Host 'Triggered --check-update on the running panel.'
    }
}
finally {
    Pop-Location
}
