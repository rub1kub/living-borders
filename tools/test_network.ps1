<#
.SYNOPSIS
    Run six headless loopback tests. Requires a Godot 4 editor and free UDP port 28741.
.EXAMPLE
    ./tools/test_network.ps1 -Godot godot4
.EXAMPLE
    $env:GODOT = 'godot'
    ./tools/test_network.ps1
#>
[CmdletBinding()]
param([string]$Godot = $env:GODOT)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Godot)) { $Godot = 'godot' }
$editor = (Get-Command -Name $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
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
        ArgumentList = @('--headless', '--path', 'prototype', '--log-file', ('"{0}.log"' -f $prefix)) + $Arguments
        RedirectStandardOutput = "$prefix.out"
        RedirectStandardError = "$prefix.err"
        PassThru = $true
    }
    if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
        $start.WindowStyle = 'Hidden'
    }
    [pscustomobject]@{ Process = Start-Process @start; Prefix = $prefix }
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

function Test-PrilivMatch([string]$Script, [int]$Count, [switch]$CustomWorld) {
    # Do not accidentally join a running match or a second test suite.
    $probe = [Net.Sockets.UdpClient]::new()
    try { $probe.Client.Bind([Net.IPEndPoint]::new([Net.IPAddress]::Loopback, 28741)) }
    catch { throw 'Cannot bind 127.0.0.1:28741/UDP. Close any other local host or test first.' }
    finally { $probe.Dispose() }
    $peers = @()
    $marker = if ($CustomWorld) { 'world ' } elseif ($Script -eq 'net_draw_check') { 'draw ' } else { '' }
    $case = if ($CustomWorld) { "${Script}_world" } else { $Script }
    try {
        for ($i = 0; $i -lt $Count; $i++) {
            $role = if ($i -eq 0) { 'host' } else { 'client' }
            $launch = @('--script', "../tools/$Script.gd", '--', $role, "$Count")
            if ($CustomWorld) { $launch += 'world' }
            $peers += Start-PrilivPeer "$case-$Count-$i" $launch
            Start-Sleep -Milliseconds 200
        }
        $seats = @()
        foreach ($peer in $peers) {
            $result = Read-PrilivResult $peer 30
            if ($result -notmatch "(?m)^PASS ${marker}seat ([0-3])\b") {
                throw "No successful seat report. See $($peer.Prefix).*"
            }
            $seats += [int]$Matches[1]
            if ($peer -eq $peers[0] -and $result -notmatch "(?m)^PASS ${marker}server $Count\b") {
                throw "Missing host verification. See $($peer.Prefix).*"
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
foreach ($scriptName in 'net_check', 'net_draw_check') {
    foreach ($count in 2, 4) {
        Test-PrilivMatch $scriptName $count
    }
}
foreach ($count in 2, 4) {
    Test-PrilivMatch 'net_draw_check' $count -CustomWorld
}
Write-Host 'PASS 6/6 loopback tests'
