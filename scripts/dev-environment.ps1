param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet("start", "status", "stop", "run-opcua", "run-gateway", "logs-opcua", "logs-gateway")]
    [string]$Action
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$RuntimePath = Join-Path $ProjectRoot "data\runtime"
$PythonPath = Join-Path $ProjectRoot ".venv\Scripts\python.exe"

$OpcUaPidFile = Join-Path $RuntimePath "opcua-server.pid"
$GatewayPidFile = Join-Path $RuntimePath "gateway.pid"

# Separate signals enforce the shutdown order: Gateway first, OPC UA server second.
$GatewayStopSignal = Join-Path $RuntimePath "gateway_stop"
$OpcUaStopSignal = Join-Path $RuntimePath "opcua-server.stop"

$OpcUaLog = Join-Path $RuntimePath "opcua-server.log"
$GatewayLog = Join-Path $RuntimePath "gateway.log"

$OpcUaModule = "simulator.industrial_assets.opcua_server"
$GatewayModule = "edge.industrial_gateway.gateway"

$OpcUaPort = 4840
$MqttPort = 1883
$StartupTimeoutSeconds = 30
$ShutdownTimeoutSeconds = 20

function Initialize-Runtime {
    if (-not (Test-Path $RuntimePath)) {
        New-Item -ItemType Directory -Path $RuntimePath -Force |
        Out-Null
    }
}


function Import-DotEnv {
    $DotEnvPath = Join-Path $ProjectRoot ".env"

    if (-not (Test-Path $DotEnvPath -PathType Leaf)) {
        throw "Configuration file not found: $DotEnvPath"
    }

    foreach ($Line in Get-Content -Path $DotEnvPath) {
        $Entry = $Line.Trim()

        if (-not $Entry -or $Entry.StartsWith("#")) {
            continue
        }

        # Split only at the first '=' so values may contain '=' characters.
        $SeparatorIndex = $Entry.IndexOf("=")

        if ($SeparatorIndex -le 0) {
            throw "Invalid .env entry. Expected KEY=VALUE."
        }

        $Name = $Entry.Substring(0, $SeparatorIndex).Trim()
        $Value = $Entry.Substring($SeparatorIndex + 1).Trim()

        if ($Name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
            throw "Invalid environment variable name in .env: $Name"
        }

        # Remove one matching pair of surrounding quotes without logging the value.
        if ($Value.Length -ge 2) {
            $FirstCharacter = $Value[0]
            $LastCharacter = $Value[$Value.Length - 1]

            if (($FirstCharacter -eq '"' -and $LastCharacter -eq '"') -or
                ($FirstCharacter -eq "'" -and $LastCharacter -eq "'")) {
                $Value = $Value.Substring(1, $Value.Length - 2)
            }
        }

        # Match python-dotenv override=False: preserve variables already supplied by the process.
        $ExistingValue = [Environment]::GetEnvironmentVariable($Name, "Process")
        if ($null -eq $ExistingValue) {
            [Environment]::SetEnvironmentVariable($Name, $Value, "Process")
        }
    }
}

function Get-GatewayTransport {
    $Transport = $env:GATEWAY_TRANSPORT

    if ([string]::IsNullOrWhiteSpace($Transport)) {
        $Transport = "local_mqtt"
    }

    if ([string]::IsNullOrWhiteSpace($env:MQTT_HOST)) {
        $env:MQTT_HOST = "127.0.0.1"
    }

    if ([string]::IsNullOrWhiteSpace($env:MQTT_PORT)) {
        $env:MQTT_PORT = "1883"
    }

    return $Transport.Trim().ToLowerInvariant()
}

function Test-GatewayConfiguration {
    $Transport = Get-GatewayTransport

    switch ($Transport) {
        "azure_iot_hub" {
            $RequiredVariables = @(
                "IOTHUB_HOSTNAME",
                "IOTHUB_DEVICE_ENDPOINT",
                "IOTHUB_DEVICE_ID",
                "IOTHUB_DEVICE_KEY"
            )

            foreach ($VariableName in $RequiredVariables) {
                $VariableValue = [Environment]::GetEnvironmentVariable(
                    $VariableName,
                    "Process"
                )

                if ([string]::IsNullOrWhiteSpace($VariableValue)) {
                    throw "Missing required Azure configuration variable: $VariableName"
                }
            }

            if ($env:IOTHUB_HOSTNAME -match '://|/') {
                throw "IOTHUB_HOSTNAME must contain only the IoT Hub hostname."
            }

            if ($env:IOTHUB_DEVICE_ENDPOINT -match '://|/') {
                throw "IOTHUB_DEVICE_ENDPOINT must contain only the device endpoint hostname."
            }

            Write-Host "Gateway transport : Azure IoT Hub"
            Write-Host "IoT Hub hostname  : $env:IOTHUB_HOSTNAME"
            Write-Host "Device endpoint   : $env:IOTHUB_DEVICE_ENDPOINT"
            Write-Host "IoT Hub device ID : $env:IOTHUB_DEVICE_ID"
            Write-Host "Device key        : configured (hidden)"
        }

        "local_mqtt" {
            if ([string]::IsNullOrWhiteSpace($env:MQTT_HOST)) {
                $env:MQTT_HOST = "127.0.0.1"
            }

            if ([string]::IsNullOrWhiteSpace($env:MQTT_PORT)) {
                $env:MQTT_PORT = "1883"
            }

            $ParsedPort = 0
            if (-not [int]::TryParse($env:MQTT_PORT, [ref]$ParsedPort) -or
                $ParsedPort -lt 1 -or $ParsedPort -gt 65535) {
                throw "MQTT_PORT must be an integer between 1 and 65535."
            }

            Write-Host "Gateway transport : Local MQTT"
            Write-Host "MQTT broker       : $env:MQTT_HOST`:$ParsedPort"
        }

        default {
            throw "Unsupported GATEWAY_TRANSPORT '$Transport'. Use local_mqtt or azure_iot_hub."
        }
    }

    return $Transport
}

function Test-TcpPort {
    param(
        [string]$HostName,
        [int]$Port
    )

    $Client = New-Object System.Net.Sockets.TcpClient

    try {
        $AsyncResult = $Client.BeginConnect(
            $HostName,
            $Port,
            $null,
            $null
        )

        if (-not $AsyncResult.AsyncWaitHandle.WaitOne(1000, $false)) {
            return $false
        }

        $Client.EndConnect($AsyncResult)
        return $true
    }
    catch {
        return $false
    }
    finally {
        $Client.Close()
    }
}

function Get-TrackedProcess {
    param(
        [string]$PidFile,
        [string]$ExpectedModule
    )

    if (-not (Test-Path $PidFile)) {
        return $null
    }

    $PidContent = (Get-Content $PidFile -Raw).Trim()
    $ProcessId = 0

    if (-not [int]::TryParse($PidContent, [ref]$ProcessId)) {
        Write-Warning "Invalid PID file: $PidFile"
        Remove-Item $PidFile -Force
        return $null
    }

    try {
        $ProcessInfo = Get-CimInstance Win32_Process `
            -Filter "ProcessId = $ProcessId" `
            -ErrorAction Stop

        if (-not $ProcessInfo) {
            Remove-Item $PidFile -Force
            return $null
        }

        $ActualExecutable = [System.IO.Path]::GetFullPath(
            $ProcessInfo.ExecutablePath
        )

        $ExpectedExecutable = [System.IO.Path]::GetFullPath(
            $PythonPath
        )

        $ExpectedCommand = "-m $ExpectedModule"

        $IsExpectedProcess = (
            $ActualExecutable -ieq $ExpectedExecutable -and
            $ProcessInfo.CommandLine.IndexOf(
                $ExpectedCommand,
                [System.StringComparison]::OrdinalIgnoreCase
            ) -ge 0
        )

        if (-not $IsExpectedProcess) {
            Write-Warning "PID $ProcessId does not match $ExpectedModule. PID file removed; process left untouched."
            Remove-Item $PidFile -Force
            return $null
        }

        return Get-Process -Id $ProcessId -ErrorAction Stop
    }
    catch {
        Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
        return $null
    }
}

function Wait-TcpPort {
    param(
        [string]$HostName,
        [int]$Port,
        [int]$TimeoutSeconds
    )

    $Deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    while ((Get-Date) -lt $Deadline) {
        if (Test-TcpPort -HostName $HostName -Port $Port) {
            return $true
        }

        Start-Sleep -Milliseconds 500
    }

    return $false
}

function Start-ManagedProcess {
    param(
        [string]$Module,
        [string]$PidFile,
        [string]$StdOutLog,
        [string]$StdErrLog
    )

    # Start each managed run with clean log files so old output is not mistaken for current activity.
    Set-Content -Path $StdOutLog -Value "" -Encoding UTF8
    Set-Content -Path $StdErrLog -Value "" -Encoding UTF8

    $Process = Start-Process `
        -FilePath $PythonPath `
        -ArgumentList @("-u", "-m", $Module) `
        -WorkingDirectory $ProjectRoot `
        -RedirectStandardOutput $StdOutLog `
        -RedirectStandardError $StdErrLog `
        -WindowStyle Hidden `
        -PassThru

    Set-Content -Path $PidFile -Value $Process.Id -Encoding ASCII

    return $Process
}

function Get-MosquittoStatus {
    try {
        $Service = Get-Service -Name "mosquitto" -ErrorAction Stop
        $PortAvailable = Test-TcpPort -HostName $env:MQTT_HOST -Port ([int]$env:MQTT_PORT)

        return @{
            Service = $Service.Status
            Port    = $PortAvailable
        }
    }
    catch {
        return @{
            Service = "Not found"
            Port    = $false
        }
    }
}

function Show-Status {
    $OpcUaProcess = Get-TrackedProcess $OpcUaPidFile $OpcUaModule
    $GatewayProcess = Get-TrackedProcess $GatewayPidFile $GatewayModule
    $Transport = Get-GatewayTransport

    Write-Host "`nIndustrial Cloud Development Environment"
    Write-Host "----------------------------------------"
    Write-Host "Gateway transport : $Transport"

    if ($Transport -eq "local_mqtt") {
        $Mqtt = Get-MosquittoStatus
        Write-Host ("Mosquitto service : {0}" -f $Mqtt.Service)
        Write-Host ("MQTT broker port  : {0}" -f $(if ($Mqtt.Port) { "Available" } else { "Unavailable" }))
    }
    elseif ($Transport -eq "azure_iot_hub") {
        Write-Host ("IoT Hub hostname  : {0}" -f $(if ($env:IOTHUB_HOSTNAME) { $env:IOTHUB_HOSTNAME } else { "Not configured" }))
        Write-Host ("Device endpoint   : {0}" -f $(if ($env:IOTHUB_DEVICE_ENDPOINT) { $env:IOTHUB_DEVICE_ENDPOINT } else { "Not configured" }))
        Write-Host ("IoT Hub device ID : {0}" -f $(if ($env:IOTHUB_DEVICE_ID) { $env:IOTHUB_DEVICE_ID } else { "Not configured" }))
    }

    Write-Host ("OPC UA process    : {0}" -f $(if ($OpcUaProcess) { "Running (PID $($OpcUaProcess.Id))" } else { "Stopped" }))
    Write-Host ("OPC UA port 4840  : {0}" -f $(if (Test-TcpPort "127.0.0.1" $OpcUaPort) { "Available" } else { "Unavailable" }))
    Write-Host ("Gateway process   : {0}" -f $(if ($GatewayProcess) { "Running (PID $($GatewayProcess.Id))" } else { "Stopped" }))
    Write-Host ""
}

function Start-Environment {
    Initialize-Runtime
    Import-DotEnv
    $Transport = Test-GatewayConfiguration

    if (-not (Test-Path $PythonPath)) {
        throw "Python virtual environment not found: $PythonPath"
    }

    if (Get-TrackedProcess $OpcUaPidFile $OpcUaModule) {
        throw "OPC UA server is already running."
    }

    if (Get-TrackedProcess $GatewayPidFile $GatewayModule) {
        throw "Gateway is already running."
    }

    if (Test-TcpPort "127.0.0.1" $OpcUaPort) {
        throw "OPC UA port 4840 is already occupied by an unmanaged process."
    }

    if ($Transport -eq "local_mqtt") {
        $Mqtt = Get-MosquittoStatus

        if ($Mqtt.Service -ne "Running" -or -not $Mqtt.Port) {
            throw "Mosquitto service or MQTT broker port is unavailable."
        }
    }

    # Remove stale signals so a previous shutdown cannot stop new processes.
    Remove-Item $GatewayStopSignal, $OpcUaStopSignal `
        -Force -ErrorAction SilentlyContinue

    Write-Host "Starting OPC UA server..."

    $OpcUaProcess = Start-ManagedProcess `
        -Module $OpcUaModule `
        -PidFile $OpcUaPidFile `
        -StdOutLog $OpcUaLog `
        -StdErrLog "$OpcUaLog.err"

    if (-not (Wait-TcpPort "127.0.0.1" $OpcUaPort $StartupTimeoutSeconds)) {
        if (-not $OpcUaProcess.HasExited) {
            Stop-Process -Id $OpcUaProcess.Id -Force
        }

        Remove-Item $OpcUaPidFile -Force -ErrorAction SilentlyContinue
        throw "OPC UA server did not become ready. Check $OpcUaLog.err"
    }

    Write-Host "OPC UA server ready."
    Write-Host "Starting Industrial Gateway..."

    $GatewayProcess = Start-ManagedProcess `
        -Module $GatewayModule `
        -PidFile $GatewayPidFile `
        -StdOutLog $GatewayLog `
        -StdErrLog "$GatewayLog.err"

    Start-Sleep -Seconds 2

    if ($GatewayProcess.HasExited) {
        # Gateway startup failed, so only the OPC UA server needs to stop.
        New-Item -ItemType File -Path $OpcUaStopSignal -Force |
        Out-Null

        $Deadline = (Get-Date).AddSeconds($ShutdownTimeoutSeconds)

        while ((Get-Date) -lt $Deadline) {
            if (-not (Get-TrackedProcess $OpcUaPidFile $OpcUaModule)) {
                break
            }

            Start-Sleep -Milliseconds 500
        }

        $RemainingProcess = Get-TrackedProcess $OpcUaPidFile $OpcUaModule

        if ($RemainingProcess) {
            Write-Warning "OPC UA graceful shutdown timed out. Stopping PID $($RemainingProcess.Id)."
            Stop-Process -Id $RemainingProcess.Id -Force
        }

        Remove-Item $GatewayPidFile, $OpcUaPidFile `
            -Force -ErrorAction SilentlyContinue
        Remove-Item $GatewayStopSignal, $OpcUaStopSignal `
            -Force -ErrorAction SilentlyContinue

        throw "Gateway failed during startup. Check $GatewayLog.err"
    }

    Write-Host "Gateway process started."
    Show-Status
}

function Invoke-ForegroundModule {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("opcua", "gateway")]
        [string]$Component
    )

    Initialize-Runtime
    Import-DotEnv

    if (-not (Test-Path $PythonPath -PathType Leaf)) {
        throw "Python virtual environment not found: $PythonPath"
    }

    if ($Component -eq "opcua") {
        if (Test-TcpPort "127.0.0.1" $OpcUaPort) {
            throw "OPC UA port 4840 is already occupied. Use the managed start mode or stop the existing server first."
        }

        Remove-Item $OpcUaStopSignal -Force -ErrorAction SilentlyContinue
        $Module = $OpcUaModule
        Write-Host "Running OPC UA Server in the foreground. Press Ctrl+C to stop."
    }
    else {
        $Transport = Test-GatewayConfiguration

        if (-not (Test-TcpPort "127.0.0.1" $OpcUaPort)) {
            throw "OPC UA server is not reachable on 127.0.0.1:4840. Start it in another terminal first."
        }

        if ($Transport -eq "local_mqtt") {
            $Mqtt = Get-MosquittoStatus

            if ($Mqtt.Service -ne "Running" -or -not $Mqtt.Port) {
                throw "Mosquitto service or MQTT broker port is unavailable."
            }
        }

        Remove-Item $GatewayStopSignal -Force -ErrorAction SilentlyContinue
        $Module = $GatewayModule
        Write-Host "Running Industrial Gateway in the foreground. Press Ctrl+C to stop."
    }

    # Unbuffered output makes Python log messages visible immediately in this terminal.
    & $PythonPath -u -m $Module
    $ExitCode = $LASTEXITCODE

    if ($ExitCode -ne 0) {
        throw "$Component process exited with code $ExitCode."
    }
}

function Watch-ProcessLogs {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("opcua", "gateway")]
        [string]$Component
    )

    if ($Component -eq "opcua") {
        $StdOutLog = $OpcUaLog
        $StdErrLog = "$OpcUaLog.err"
        $Title = "OPC UA Server"
    }
    else {
        $StdOutLog = $GatewayLog
        $StdErrLog = "$GatewayLog.err"
        $Title = "Industrial Gateway"
    }

    if (-not (Test-Path $StdOutLog)) {
        New-Item -ItemType File -Path $StdOutLog -Force | Out-Null
    }

    if (-not (Test-Path $StdErrLog)) {
        New-Item -ItemType File -Path $StdErrLog -Force | Out-Null
    }

    Write-Host "Following $Title logs. Press Ctrl+C to stop watching."
    Write-Host "Source: $StdErrLog"

    # Python logging.basicConfig writes log records to stderr by default.
    Get-Content -Path $StdErrLog -Tail 30 -Wait
}

function Stop-Environment {
    Initialize-Runtime

    $OpcUaProcess = Get-TrackedProcess $OpcUaPidFile $OpcUaModule
    $GatewayProcess = Get-TrackedProcess $GatewayPidFile $GatewayModule

    if (-not $OpcUaProcess -and -not $GatewayProcess) {
        Remove-Item $GatewayStopSignal, $OpcUaStopSignal `
            -Force -ErrorAction SilentlyContinue
        Write-Host "No managed processes are running."
        return
    }

    # Stop Gateway first. It must close its OPC UA client session
    # while the OPC UA server is still available.
    if ($GatewayProcess) {
        New-Item -ItemType File -Path $GatewayStopSignal -Force |
        Out-Null

        Write-Host "Gateway shutdown signal created."

        $Deadline = (Get-Date).AddSeconds($ShutdownTimeoutSeconds)

        while ((Get-Date) -lt $Deadline) {
            $GatewayProcess = Get-TrackedProcess $GatewayPidFile $GatewayModule

            if (-not $GatewayProcess) {
                break
            }

            Start-Sleep -Milliseconds 500
        }

        $GatewayProcess = Get-TrackedProcess $GatewayPidFile $GatewayModule

        if ($GatewayProcess) {
            # Force termination is a fallback, not the normal shutdown path.
            Write-Warning "Gateway shutdown timeout. Stopping managed PID $($GatewayProcess.Id)."
            Stop-Process -Id $GatewayProcess.Id -Force
        }

        Remove-Item $GatewayPidFile -Force -ErrorAction SilentlyContinue
    }

    # Only request OPC UA shutdown after the Gateway process has exited.
    $OpcUaProcess = Get-TrackedProcess $OpcUaPidFile $OpcUaModule

    if ($OpcUaProcess) {
        New-Item -ItemType File -Path $OpcUaStopSignal -Force |
        Out-Null

        Write-Host "OPC UA shutdown signal created."

        $Deadline = (Get-Date).AddSeconds($ShutdownTimeoutSeconds)

        while ((Get-Date) -lt $Deadline) {
            $OpcUaProcess = Get-TrackedProcess $OpcUaPidFile $OpcUaModule

            if (-not $OpcUaProcess) {
                break
            }

            Start-Sleep -Milliseconds 500
        }

        $OpcUaProcess = Get-TrackedProcess $OpcUaPidFile $OpcUaModule

        if ($OpcUaProcess) {
            Write-Warning "OPC UA shutdown timeout. Stopping managed PID $($OpcUaProcess.Id)."
            Stop-Process -Id $OpcUaProcess.Id -Force
        }

        Remove-Item $OpcUaPidFile -Force -ErrorAction SilentlyContinue
    }

    # Remove both signals after the managed processes have stopped.
    Remove-Item $GatewayStopSignal, $OpcUaStopSignal `
        -Force -ErrorAction SilentlyContinue

    Write-Host "Managed processes stopped."
}

switch ($Action) {
    "start" { Start-Environment }
    "status" {
        if (Test-Path (Join-Path $ProjectRoot ".env")) {
            Import-DotEnv
        }
        Show-Status
    }
    "stop" { Stop-Environment }
    "run-opcua" { Invoke-ForegroundModule -Component "opcua" }
    "run-gateway" { Invoke-ForegroundModule -Component "gateway" }
    "logs-opcua" { Watch-ProcessLogs -Component "opcua" }
    "logs-gateway" { Watch-ProcessLogs -Component "gateway" }
}
