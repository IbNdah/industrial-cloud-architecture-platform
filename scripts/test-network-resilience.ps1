
[CmdletBinding()]
param(
    [int]$OutageTimeoutSeconds = 60,
    [int]$RecoveryTimeoutSeconds = 120,
    [int]$PollingIntervalSeconds = 5
)

$ErrorActionPreference = "Stop"

# Project and container configuration.
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$NetworkTestContainer = "gateway-network-test"
$GatewayContainer = "industrial-edge-gateway"

$TestContainerCreated = $false
$NetworkRuleInstalled = $false

# Resolve Docker CLI independently of the current PowerShell PATH.
$DockerCommand = Get-Command docker -ErrorAction SilentlyContinue

if ($DockerCommand) {
    $DockerExecutable = $DockerCommand.Source
}
else {
    $DockerExecutable = Join-Path $env:LOCALAPPDATA `
        "Programs\DockerDesktop\resources\bin\docker.exe"

    if (-not (Test-Path $DockerExecutable -PathType Leaf)) {
        throw "Docker CLI not found. Verify Docker Desktop installation."
    }
}

function Invoke-Docker {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Arguments
    )

    $Output = & $DockerExecutable @Arguments 2>&1
    $ExitCode = $LASTEXITCODE

    if ($ExitCode -ne 0) {
        $Details = $Output -join "`n"
        throw "Docker command failed (exit code $ExitCode): $Details"
    }

    return $Output
}

function Get-BufferCounts {
    $PythonQuery = "import sqlite3,json; c=sqlite3.connect('file:/app/data/edge_buffer.db?mode=ro',uri=True); r=c.execute('SELECT status,COUNT(*) FROM telemetry_buffer GROUP BY status').fetchall(); print(json.dumps(dict(r))); c.close()"

    $Output = Invoke-Docker -Arguments @(
        "compose", "exec", "-T",
        "edge-gateway",
        "python", "-c", $PythonQuery
    )

    return (($Output -join "`n") | ConvertFrom-Json)
}

function Show-BufferCounts {
    param(
        [Parameter(Mandatory = $true)]
        $Counts
    )

    $Pending = 0
    $Sent = 0

    if ($null -ne $Counts.PENDING) {
        $Pending = [int]$Counts.PENDING
    }

    if ($null -ne $Counts.SENT) {
        $Sent = [int]$Counts.SENT
    }

    Write-Host "SQLite status: PENDING=$Pending | SENT=$Sent"

    return $Pending
}

Push-Location $ProjectRoot

try {
    Write-Host "`n=== S4-03: Network Resilience Test ===" -ForegroundColor Cyan

    # Verify the Gateway is running.
    $GatewayStatus = Invoke-Docker -Arguments @(
        "compose", "ps", "--status", "running", "-q", "edge-gateway"
    )

    if (-not $GatewayStatus) {
        throw "The edge-gateway service is not running."
    }

    # Prevent interference with an existing test container.
    $ExistingContainer = Invoke-Docker -Arguments @(
        "ps", "-a",
        "--filter", "name=^/$NetworkTestContainer$",
        "--format", "{{.Names}}"
    )

    if ($ExistingContainer) {
        throw "Container '$NetworkTestContainer' already exists. Inspect and remove it before running this test."
    }

    Write-Host "`n[1/5] Checking initial SQLite state..." -ForegroundColor Yellow

    $InitialCounts = Get-BufferCounts
    Show-BufferCounts -Counts $InitialCounts | Out-Null

    Write-Host "`n[2/5] Starting temporary network test container..." -ForegroundColor Yellow

    $ContainerOutput = Invoke-Docker -Arguments @(
        "run", "-d",
        "--name", $NetworkTestContainer,
        "--network", "container:$GatewayContainer",
        "--cap-add", "NET_ADMIN",
        "nicolaka/netshoot",
        "sleep", "infinity"
    )

    if (-not $ContainerOutput) {
        throw "Failed to start the temporary network test container."
    }

    $TestContainerCreated = $true

    Write-Host "Temporary network container started."

    Write-Host "`n[3/5] Blocking outbound MQTT/TLS traffic on TCP 8883..." -ForegroundColor Yellow

    $null = Invoke-Docker -Arguments @(
        "exec", $NetworkTestContainer,
        "iptables", "-I", "OUTPUT", "1",
        "-p", "tcp", "--dport", "8883",
        "-j", "REJECT"
    )

    $NetworkRuleInstalled = $true

    Write-Host "Network restriction active."

    $OutageStart = Get-Date
    $PendingDuringOutage = 0

    while (((Get-Date) - $OutageStart).TotalSeconds -lt $OutageTimeoutSeconds) {
        Start-Sleep -Seconds $PollingIntervalSeconds

        $Counts = Get-BufferCounts
        $PendingDuringOutage = Show-BufferCounts -Counts $Counts

        if ($PendingDuringOutage -gt 0) {
            break
        }
    }

    if ($PendingDuringOutage -le 0) {
        throw "No pending telemetry detected during the outage."
    }

    Write-Host "PASS: Telemetry is buffered locally during the outage." -ForegroundColor Green

    Write-Host "`n[4/5] Restoring MQTT connectivity..." -ForegroundColor Yellow

    $null = Invoke-Docker -Arguments @(
        "exec", $NetworkTestContainer,
        "iptables", "-D", "OUTPUT",
        "-p", "tcp", "--dport", "8883",
        "-j", "REJECT"
    )

    $NetworkRuleInstalled = $false

    $RecoveryStart = Get-Date
    $PendingAfterRecovery = $PendingDuringOutage

    while (((Get-Date) - $RecoveryStart).TotalSeconds -lt $RecoveryTimeoutSeconds) {
        Start-Sleep -Seconds $PollingIntervalSeconds

        $Counts = Get-BufferCounts
        $PendingAfterRecovery = Show-BufferCounts -Counts $Counts

        if ($PendingAfterRecovery -eq 0) {
            break
        }
    }

    if ($PendingAfterRecovery -ne 0) {
        throw "Pending telemetry was not fully delivered within the recovery timeout."
    }

    Write-Host "PASS: Pending telemetry was delivered after recovery." -ForegroundColor Green

    Write-Host "`n[5/5] Final SQLite verification..." -ForegroundColor Yellow

    $FinalCounts = Get-BufferCounts
    Show-BufferCounts -Counts $FinalCounts | Out-Null

    Write-Host "`nS4-03 RESULT: PASSED" -ForegroundColor Green
}
catch {
    Write-Host "`nS4-03 RESULT: FAILED" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    $TestFailed = $true
}
finally {
    Write-Host "`nCleaning up temporary network resources..." -ForegroundColor Yellow

    if ($NetworkRuleInstalled -and $TestContainerCreated) {
        & $DockerExecutable exec $NetworkTestContainer `
            iptables -D OUTPUT -p tcp --dport 8883 -j REJECT 2>&1 | Out-Null

        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Could not remove the network rule automatically."
        }
    }

    if ($TestContainerCreated) {
        & $DockerExecutable rm -f $NetworkTestContainer 2>&1 | Out-Null

        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Could not remove the temporary network container."
        }
        else {
            Write-Host "Temporary container removed."
        }
    }

    Pop-Location
}

if ($TestFailed) {
    throw "S4-03 network resilience test failed."
}
