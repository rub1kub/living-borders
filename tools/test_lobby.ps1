<#
.SYNOPSIS
    Drive two simultaneous headless game windows over loopback through the UI.
.EXAMPLE
    ./tools/test_lobby.ps1 -Godot godot4
#>
[CmdletBinding()]
param([string]$Godot = $env:GODOT, [switch]$Capture, [switch]$CoopOnly)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Godot)) { $Godot = 'godot' }
$editor = (Get-Command -Name $Godot -CommandType Application | Select-Object -First 1).Source
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path ([IO.Path]::GetTempPath()) ('priliv-lobby-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $logs | Out-Null
Write-Host "Lobby UI test logs: $logs"

function Start-LobbyPeer([string]$Role, [int]$Bots) {
    $prefix = Join-Path $logs "$Role-$Bots"
    $graphics = $Capture -and $Role -ne 'import'
    # Keep a single --headless argument as an array so += appends separate
    # switches instead of concatenating the entire command into one string.
    [string[]]$arguments = if ($graphics) {
        @('--windowed', '--position', '-3200,-3200', '--resolution', '960x540', '--rendering-method', 'gl_compatibility', '--audio-driver', 'Dummy')
    } else { @('--headless') }
    $arguments += @('--max-fps', '30', '--path', 'prototype', '--log-file', ('"{0}.log"' -f $prefix))
    if ($Role -eq 'import') { $arguments += '--import' }
    else { $arguments += @('--script', '../tools/lobby_input.gd', '--', $Role, "$Bots", '--silent') }
    if ($graphics) { $arguments += @("--shots", "--small") }
    $start = @{
        FilePath = $editor
        WorkingDirectory = $root
        ArgumentList = $arguments
        RedirectStandardOutput = "$prefix.out"
        RedirectStandardError = "$prefix.err"
        PassThru = $true
    }
    if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) { $start.WindowStyle = 'Hidden' }
    $peerProcess = Start-Process @start
    # Windows PowerShell 5.1 needs a live handle to retain ExitCode after WaitForExit.
    if ($PSVersionTable.PSEdition -eq 'Desktop') { $null = $peerProcess.Handle }
    [pscustomobject]@{ Process = $peerProcess; Prefix = $prefix; Role = $Role }
}

function Wait-LobbyPeer($Peer, [string]$Pattern, [int]$Seconds = 100) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt $Seconds) {
        $exited = $Peer.Process.WaitForExit(150)
        if ($exited) { $Peer.Process.WaitForExit() }
        $lines = foreach ($ext in 'log', 'out', 'err') {
            $file = "$($Peer.Prefix).$ext"
            if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Encoding UTF8 }
        }
        $bad = $lines -match 'ERROR:|Assertion failed|^FAIL |Failed to load'
        if ($bad) {
            $lines | Select-String -Pattern 'ERROR:|Assertion failed|^FAIL |Failed to load' -Context 0,1 |
                Select-Object -First 3 | ForEach-Object { Write-Host $_.Line $_.Context.PostContext }
            throw "Lobby test error. See $($Peer.Prefix).*"
        }
        if ($Pattern -eq '^READY lobby' -and ($lines -match $Pattern) -and -not $exited) { return }
        if ($exited) {
            if ($Peer.Process.ExitCode -ne 0 -or ($Pattern -and -not ($lines -match $Pattern))) {
                throw "Unexpected exit or missing $Pattern. See $($Peer.Prefix).*"
            }
            $lines -match '^(PASS lobby|Input QA:)' | Select-Object -Unique | ForEach-Object { Write-Host $_ }
            return
        }
    }
    throw "Timed out. See $($Peer.Prefix).*"
}

function Close-LobbyPeer($Peer) {
    if (-not $Peer.Process.HasExited) {
        Stop-Process -InputObject $Peer.Process -Force -ErrorAction SilentlyContinue
    }
    $Peer.Process.Dispose()
}

if (-not (Test-Path -LiteralPath (Join-Path $root 'prototype/.godot/imported'))) {
    $import = Start-LobbyPeer 'import' 0
    try { Wait-LobbyPeer $import '' 180 } finally { Close-LobbyPeer $import }
}
$cases = if ($CoopOnly) { @(3) } else { @(0, 3) }
foreach ($bots in $cases) {
    $probe = [Net.Sockets.UdpClient]::new()
    try { $probe.Client.Bind([Net.IPEndPoint]::new([Net.IPAddress]::Loopback, 28741)) }
    catch { throw 'Loopback UDP 28741 is in use. Close the other match or test first.' }
    finally { $probe.Dispose() }
    $peers = @()
    try {
        $peers += Start-LobbyPeer 'host' $bots
        Wait-LobbyPeer $peers[0] '^READY lobby' 60
        $peers += Start-LobbyPeer 'client' $bots
        Wait-LobbyPeer $peers[1] "^PASS lobby client, 2 players \+ $bots bots"
        Wait-LobbyPeer $peers[0] "^PASS lobby host, 2 players \+ $bots bots"
    }
    finally { foreach ($peer in $peers) { Close-LobbyPeer $peer } }
}
Write-Host "PASS $($cases.Count)/$($cases.Count) lobby input tests"
