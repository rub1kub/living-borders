<#
.SYNOPSIS
    Play a match on two disposable copies of the embedded Godot release.
.EXAMPLE
    ./tools/check_export.ps1
.EXAMPLE
    ./tools/check_export.ps1 -Game ./build/Priliv.exe -Coop
.EXAMPLE
    # Opt in to an online check. Both clients use the release's configured
    # directory. Only the guest receives the private invitation.
    ./tools/check_export.ps1 -Game ./build/Priliv.exe -Relay
.EXAMPLE
    # Join a private test host from a second computer or OS. Supply its
    # TIDE_ROOM_CODE in the process environment, never on the command line.
    ./tools/check_export.ps1 -Game ./build/Priliv.exe -Relay -Role Guest
.EXAMPLE
    ./tools/check_export.ps1 -Role Host
    # After READY export, start -Role Guest on the same loopback transport.
    ./tools/check_export.ps1 -Game ./build/Priliv.x86_64 -Role Guest
    # Use -Coop on both ends for two allies against 14 bots.
.NOTES
    On Linux without PowerShell, from the repository root (guest example):
    (
      set -eu
      d=$(mktemp -d /tmp/priliv-check.XXXXXXXXXX)
      trap 'cd / && rm -rf -- "$d"' EXIT
      cp build/Priliv.x86_64 "$d/game"
      cp tools/export_check.gd "$d/"
      cd "$d"
      chmod u+x game
      printf '[application]\nrun/flush_stdout_on_print=true\n[autoload]\nExportCheck="%s/export_check.gd"\n' "$PWD" >override.cfg
      mkdir data local
      export HOME="$PWD" APPDATA="$PWD/data" LOCALAPPDATA="$PWD/local" XDG_DATA_HOME="$PWD/data"
      export XDG_CONFIG_HOME="$PWD/local" XDG_CACHE_HOME="$PWD/local" TMPDIR="$PWD"
      timeout -k 3s 110s ./game --headless --audio-driver Dummy --max-fps 60 --log-file "$PWD/game.log" -- --silent guest
    )
    Keep override.cfg and the external script out of the shipping directory.
#>
[CmdletBinding()]
param(
    [string]$Game,
    [ValidateSet('Both', 'Host', 'Guest')][string]$Role = 'Both',
    [switch]$Coop,
    [switch]$Relay,
    [switch]$MixedPatch,
    [switch]$Placement,
    [switch]$CustomRules,
    [ValidateRange(1, 600)][int]$TimeoutSeconds = 110
)

$ErrorActionPreference = 'Stop'
$windows = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
if (!$Game) {
    $name = if ($windows) { 'Priliv.exe' } else { 'Priliv.x86_64' }
    $Game = Join-Path (Split-Path -Parent $PSScriptRoot) "build/$name"
}
$source = (Get-Item -LiteralPath $Game).FullName
$scriptFile = Join-Path $PSScriptRoot 'export_check.gd'
$scenario = if ($Coop) { 'coop' } else { 'duel' }

if ($Relay -and $Role -eq 'Host') {
    throw 'Use -Relay with both clients or join a test host with -Role Guest.'
}
if ($Relay -and $Role -eq 'Guest' -and $env:TIDE_ROOM_CODE -cnotmatch '\A[A-Z0-9]{8}\z') {
    throw 'A relay guest requires TIDE_ROOM_CODE from the private test host.'
}
if (!$Relay -and $Role -ne 'Guest') {
    $socket = [Net.Sockets.UdpClient]::new()
    try {
        $socket.ExclusiveAddressUse = $true
        $socket.Client.Bind([Net.IPEndPoint]::new([Net.IPAddress]::Loopback, 28741))
    } catch { throw 'Loopback UDP 28741 is unavailable. No match started.' }
    finally { $socket.Dispose() }
}

function Start-ExportPeer([string]$Side, [string]$Invitation) {
    $dir = (New-Item -ItemType Directory -Path (Join-Path $scratch $Side)).FullName
    $binary = Join-Path $dir ([IO.Path]::GetFileName($source))
    $check = Join-Path $dir 'export_check.gd'
    Copy-Item -LiteralPath $source -Destination $binary
    Copy-Item -LiteralPath $scriptFile -Destination $check
    if (!$windows) {
        chmod u+x $binary
        if ($LASTEXITCODE) { throw "Cannot make $binary executable" }
    }

    # No editor, second pack, project sources or replacement main scene.
    $external = ConvertTo-Json -InputObject $check.Replace('\', '/') -Compress
    $config = @"
[application]
run/flush_stdout_on_print=true
[autoload]
ExportCheck=$external
"@
    [IO.File]::WriteAllText((Join-Path $dir 'override.cfg'), $config, [Text.UTF8Encoding]::new($false))
    $data = (New-Item -ItemType Directory -Path (Join-Path $dir 'data')).FullName
    $local = (New-Item -ItemType Directory -Path (Join-Path $dir 'local')).FullName
    $log = Join-Path $dir 'game.log'
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $binary
    $info.WorkingDirectory = $dir
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.WindowStyle = 'Hidden'
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    $info.Arguments = '--headless --audio-driver Dummy --max-fps 60 --log-file "{0}" -- --silent {1}' -f $log, $Side
    if ($Coop) { $info.Arguments += ' --coop' }
    if ($Placement) { $info.Arguments += ' --placement' }
    if ($CustomRules) { $info.Arguments += ' --custom-rules' }
    if ($MixedPatch) { $info.Arguments += ' --mixed-patch' }
    $info.EnvironmentVariables.Remove('TIDE_ROOM_CODE')
    if ($Relay) {
        $info.Arguments += ' --relay'
        if ($Side -eq 'guest') { $info.EnvironmentVariables['TIDE_ROOM_CODE'] = $Invitation }
    }
    # Set only this child's environment. Never switch the caller's profile.
    foreach ($key in 'HOME','USERPROFILE','TEMP','TMP','TMPDIR') { $info.EnvironmentVariables[$key] = $dir }
    foreach ($key in 'APPDATA','XDG_DATA_HOME') { $info.EnvironmentVariables[$key] = $data }
    foreach ($key in 'LOCALAPPDATA','XDG_CONFIG_HOME','XDG_CACHE_HOME') { $info.EnvironmentVariables[$key] = $local }

    $process = [Diagnostics.Process]::Start($info)
    [pscustomobject]@{
        Side = $Side
        Process = $process
        Log = $log
        Timer = [Diagnostics.Stopwatch]::StartNew()
        Output = $process.StandardOutput.ReadToEndAsync()
        Errors = $process.StandardError.ReadToEndAsync()
        Ready = $false
        Invitation = ''
        Done = $false
    }
}

function Update-ExportPeer($Peer) {
    if ($Peer.Done) { return }
    $exited = $Peer.Process.WaitForExit(100)
    $lines = @()
    if (Test-Path -LiteralPath $Peer.Log) {
        $lines = @(Get-Content -LiteralPath $Peer.Log -Encoding UTF8)
    }
    $side = $Peer.Side
    if ($exited) {
        if (!$lines.Count) { $lines = $Peer.Output.GetAwaiter().GetResult() -split '\r?\n' }
        $lines += $Peer.Errors.GetAwaiter().GetResult() -split '\r?\n'
    }
    if (!$Peer.Ready -and $side -eq 'host') {
        $notice = $lines -cmatch '^READY export( [A-Z0-9]{8})?$' | Select-Object -First 1
        if ($notice) {
            if ($Relay) {
                if ($notice -cnotmatch '^READY export ([A-Z0-9]{8})$') { throw 'Missing invitation' }
                $Peer.Invitation = $Matches[1]
            }
            $Peer.Ready = $true
            Write-Host 'READY export'
        }
    }
    # Keep the room code out of diagnostics even on failure or timeout.
    $lines = @($lines -notmatch '^READY export')
    if ($lines -match 'ERROR:|^FAIL export|Parse Error:|Failed to load') {
        $lines | Select-Object -Last 24 | ForEach-Object { Write-Host $_ }
        throw "Export test failed on $side"
    }
    if (!$exited) {
        if ($Peer.Timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
            $lines | Select-Object -Last 12 | ForEach-Object { Write-Host $_ }
            throw "Export test timed out on $side after $TimeoutSeconds seconds"
        }
        return
    }
    $lines -match '^(BOOT export|STATE |PASS declared|PASS placement|PASS custom|PASS team signals|PASS export)' | ForEach-Object { Write-Host "[$side] $_" }
    $ticks = @($lines -match '^STATE ' | ForEach-Object { $_.Split(' ')[1] })
    if (
        $Peer.Process.ExitCode -ne 0 -or ($side -eq 'host' -and !$Peer.Ready) -or
        !($lines -match "^BOOT export (Windows|Linux) x86_64 .+ $scenario$") -or
        ($CustomRules -and !($lines -match '^PASS custom rules at 105s$')) -or
        ($Placement -and !($lines -match '^PASS placement [0-9]+ capitals, two free picks at tick 0$')) -or
        (!$Coop -and !$MixedPatch -and ($lines -match '^BOOT export .+ 0\.(7\.[1-9]\d*|8\.\d+) ') -and
            !($lines -match '^PASS declared war without a land transfer$')) -or
        ($ticks -join ',') -notin @('0,15,30,75,105,123', '0,45,60,75,105,123') -or !($lines -match "^PASS export $side (Windows|Linux)$")
    ) {
        throw "Incomplete export test on $side, exit code $($Peer.Process.ExitCode)"
    }
    $Peer.Done = $true
}

$tempRoot = (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).ProviderPath
$token = 'priliv-check-' + [guid]::NewGuid().ToString('N')
$scratch = (New-Item -ItemType Directory -Path (Join-Path $tempRoot $token)).FullName
$peers = @()
try {
    if ($Role -ne 'Guest') {
        $peers += Start-ExportPeer 'host'
        while (!$peers[0].Ready) { Update-ExportPeer $peers[0] }
    }
    if ($Role -ne 'Host') {
        $code = ''
        if ($Relay) {
            $code = if ($Role -eq 'Guest') { $env:TIDE_ROOM_CODE } else { $peers[0].Invitation }
        }
        $peers += Start-ExportPeer 'guest' $code
    }
    while ($peers.Done -contains $false) {
        foreach ($peer in $peers) { Update-ExportPeer $peer }
    }
    Write-Host "PASS $scenario ($Role), all six checkpoints match"
} finally {
    foreach ($peer in $peers) {
        if (!$peer.Process.HasExited) {
            $peer.Process.Kill()
            $null = $peer.Process.WaitForExit(5000)
        }
        $peer.Process.Dispose()
    }
    $resolved = (Resolve-Path -LiteralPath $scratch).ProviderPath
    if ($resolved -eq [IO.Path]::GetFullPath((Join-Path $tempRoot $token))) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
