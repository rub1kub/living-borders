<#
.SYNOPSIS
    Run headless loopback tests. Requires a Godot 4 editor and free UDP port 28741.
.EXAMPLE
    ./tools/test_network.ps1 -Godot godot4
.EXAMPLE
    ./tools/test_network.ps1 -Godot godot4 -Stress
    Run the 16-process lobby and traffic check instead of the standard suite.
.EXAMPLE
    $env:GODOT = 'godot'
    ./tools/test_network.ps1
#>
[CmdletBinding()]
param([string]$Godot = $env:GODOT, [switch]$Stress)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Godot)) { $Godot = 'godot' }
$editor = (Get-Command -Name $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
if ($Stress) {
    $availableMiB = $null
    if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
        $availableMiB = (Get-CimInstance -ClassName Win32_OperatingSystem).FreePhysicalMemory / 1024
    } elseif (Test-Path -LiteralPath '/proc/meminfo') {
        $line = Get-Content -LiteralPath '/proc/meminfo' | Where-Object { $_ -match '^MemAvailable:' }
        if ($line -match '([0-9]+) kB') { $availableMiB = [long]$Matches[1] / 1024 }
    } elseif (Get-Command vm_stat -ErrorAction SilentlyContinue) {
        $memory = vm_stat
        if ($memory[0] -match 'page size of (\d+) bytes') {
            $pageSize = [long]$Matches[1]
            $availableMiB = 0
            foreach ($line in $memory) {
                if ($line -match '^Pages (?:free|inactive|speculative):\s+(\d+)') {
                    $availableMiB += [long]$Matches[1] * $pageSize / 1MB
                }
            }
        }
    }
    if ($null -ne $availableMiB) {
        Write-Host ('Available memory before stress test: {0:N0} MiB' -f $availableMiB)
        if ($availableMiB -lt 4096) { throw 'The 16-process test needs at least 4 GiB of available memory.' }
    }
}
$fps = if ($Stress) { '24' } else { '60' }
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path ([IO.Path]::GetTempPath()) ('priliv-net-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $logs | Out-Null
Write-Host "Godot test logs: $logs"

function Start-PrilivPeer([string]$Name, [string[]]$Arguments) {
    $prefix = Join-Path $logs $Name
    # Each instance owns its log and drains both streams independently. Waiting
    # for the host with unread client pipes can stall the Windows launcher.
    $start = @{
        FilePath = $editor
        WorkingDirectory = $root
        ArgumentList = @('--headless', '--max-fps', $fps, '--path', 'prototype', '--log-file', ('"{0}.log"' -f $prefix)) + $Arguments
        RedirectStandardOutput = "$prefix.out"
        RedirectStandardError = "$prefix.err"
        PassThru = $true
    }
    if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
        $start.WindowStyle = 'Hidden'
    }
    $peerProcess = Start-Process @start
    # Windows PowerShell 5.1 needs a live handle to retain ExitCode after WaitForExit.
    if ($PSVersionTable.PSEdition -eq 'Desktop') { $null = $peerProcess.Handle }
    [pscustomobject]@{ Process = $peerProcess; Prefix = $prefix }
}

function Read-PrilivResult($Peer, [int]$Seconds) {
    $proc = $Peer.Process
    if (-not $proc.WaitForExit($Seconds * 1000)) {
        throw "Timeout after $Seconds seconds. See $($Peer.Prefix).log"
    }
    $proc.WaitForExit() # Flush redirected stdout and stderr.
    $lines = foreach ($ext in 'log', 'out', 'err') {
        $file = "$($Peer.Prefix).$ext"
        if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Encoding UTF8 }
    }
    $bad = @($lines | Where-Object { $_ -match 'ERROR:|Assertion failed|Failed to load|^FAIL\b|^TIMEOUT\b' })
    if ($proc.ExitCode -ne 0 -or $bad.Count) {
        $bad | Select-Object -First 5 | ForEach-Object { Write-Host $_ }
        throw "Godot test failed (exit $($proc.ExitCode)). See $($Peer.Prefix).*"
    }
    return ($lines -join "`n")
}

function Close-PrilivPeers($Peers) {
    foreach ($peer in $Peers) {
        if (-not $peer.Process.HasExited) {
            # Only processes created by this invocation are eligible for cleanup.
            Stop-Process -InputObject $peer.Process -Force -ErrorAction SilentlyContinue
        }
        $peer.Process.Dispose()
    }
}

function Wait-PrilivSignal($Peer, [string]$Pattern) {
    # Generating the largest map can take longer than ENet's connection timeout.
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt 60) {
        if ($Peer.Process.HasExited) {
            $null = Read-PrilivResult $Peer 1
            break
        }
        foreach ($ext in 'log', 'out') {
            $file = "$($Peer.Prefix).$ext"
            if ((Test-Path -LiteralPath $file) -and (Select-String -LiteralPath $file -Pattern $Pattern -Quiet)) {
                return
            }
        }
        Start-Sleep -Milliseconds 100
    }
    throw "Missing signal $Pattern. See $($Peer.Prefix).*"
}

function Test-PrilivMatch([string]$Script, [int]$Count, [int]$Bots = 0, [int]$Scale = 1, [switch]$CustomWorld) {
    # Do not accidentally join a running match or a second test suite.
    $probe = [Net.Sockets.UdpClient]::new()
    try { $probe.Client.Bind([Net.IPEndPoint]::new([Net.IPAddress]::Loopback, 28741)) }
    catch { throw 'Cannot bind 127.0.0.1:28741/UDP. Close any other local host or test first.' }
    finally { $probe.Dispose() }
    $peers = @()
    $marker = if ($CustomWorld) { 'world ' } elseif ($Script -eq 'net_draw_check') { 'draw ' } else { '' }
    $case = if ($CustomWorld) { "${Script}_world" } else { "${Script}_${Scale}x_${Bots}bots" }
    try {
        for ($i = 0; $i -lt $Count; $i++) {
            $role = if ($i -eq 0) { 'host' } else { 'client' }
            $launch = @('--script', "../tools/$Script.gd", '--', $role, "$Count")
            if ($CustomWorld) { $launch += 'world' }
            if ($Script -eq 'net_check') { $launch += @("$Bots", "$Scale") }
            if ($Stress) {
                if ($i -eq 1) { $launch += 'returning' }
                else { $launch += 'stress' }
                # Only fill the final seat after the earlier guest has returned.
                if ($i -eq $Count - 1) { Wait-PrilivSignal $peers[0] '^PASS lobby reconnect' }
            }
            $peers += Start-PrilivPeer "$case-$Count-$i" $launch
            if ($i -eq 0) { Wait-PrilivSignal $peers[0] '^READY host' }
            elseif ($Stress -and $i -eq 1) { Wait-PrilivSignal $peers[1] '^READY returning' }
            else { Start-Sleep -Milliseconds 100 }
        }
        $seats = @()
        foreach ($peer in $peers) {
            $result = Read-PrilivResult $peer $(if ($Stress) { 120 } else { 55 })
            if ($result -notmatch "(?m)^PASS ${marker}seat (\d+)\b") {
                throw "No successful seat report. See $($peer.Prefix).*"
            }
            $seats += [int]$Matches[1]
            if ($peer -eq $peers[0] -and $result -notmatch "(?m)^PASS ${marker}server $Count\b") {
                throw "Missing host verification. See $($peer.Prefix).*"
            }
            if ($Stress -and $peer -eq $peers[0]) {
                $result -split '\r?\n' | Where-Object { $_ -match '^(?:PASS lobby|ENet )' } |
                    Select-Object -Unique | ForEach-Object { Write-Host $_ }
            }
        }
        if ((($seats | Sort-Object) -join ',') -ne (0..($Count - 1) -join ',')) {
            throw "Wrong seats in $Script ($Count peers): $seats"
        }
        Write-Host "PASS $case ($Count peers)"
    }
    finally { Close-PrilivPeers $peers }
}

# Import only when running from a fresh checkout without Godot's asset cache.
if (-not (Test-Path -LiteralPath (Join-Path $root 'prototype/.godot/imported'))) {
    $import = Start-PrilivPeer 'import' @('--import')
    try { $null = Read-PrilivResult $import 180 }
    finally { Close-PrilivPeers @($import) }
}
if ($Stress) {
    Test-PrilivMatch 'net_check' 16 -Scale 9
    return
}
Test-PrilivMatch 'net_check' 2
Test-PrilivMatch 'net_battle' 2
Test-PrilivMatch 'net_check' 2 -Bots 1
Test-PrilivMatch 'net_check' 2 -Bots 2
Test-PrilivMatch 'net_check' 4
Test-PrilivMatch 'net_check' 6 -Bots 2 -Scale 6
Test-PrilivMatch 'net_check' 2 -Bots 14 -Scale 9
foreach ($count in 2, 4) {
    Test-PrilivMatch 'net_draw_check' $count -Bots (4 - $count)
    Test-PrilivMatch 'net_draw_check' $count -Bots (4 - $count) -Scale 3 -CustomWorld
}
Write-Host 'PASS 11/11 loopback tests'
