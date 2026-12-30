[CmdletBinding()]
param(
    [string]$Tools = (Join-Path $env:TEMP 'Godot_Isles'),
    [ValidateSet('Both','Windows','Linux')][string]$Target = 'Both',
    [string]$Go = '',
    [string]$DirectoryUrl = $env:TIDE_DIRECTORY,
    [string]$DirectoryCA = $env:TIDE_DIRECTORY_CA,
    [string]$DiscordId = $env:TIDE_DISCORD_ID,
    [string]$SteamAddon = '',
    [uint32]$SteamAppId = 0,
    [string]$OutputDirectory = ''
)
# Requires Godot 4.8 stable x86_64 Windows (including console launcher) and the
# requested official release templates, extracted to $Tools. Run from PowerShell.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$build = Join-Path $root 'build'
if ($OutputDirectory) {
    if ($OutputDirectory -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_.-]*$') { throw 'Specify a folder name inside build/' }
    $build = Join-Path $build $OutputDirectory
}
# A Steam-enabled export is opt-in, with an isolated output. The public game
# never bundles local Steam SDK binaries or a developer's steam_appid.txt.
if ($SteamAddon -or $SteamAppId) {
    if (!$SteamAddon -or !$SteamAppId -or $SteamAppId -eq 480) { throw 'Supply the GodotSteam folder and your own Steamworks App ID together' }
    if (!$OutputDirectory) { throw 'Give the private Steam build its own OutputDirectory' }
    $SteamAddon = (Get-Item -LiteralPath $SteamAddon -ErrorAction Stop).FullName
    foreach ($required in 'godotsteam.gdextension','license.md') {
        if (!(Test-Path -LiteralPath (Join-Path $SteamAddon $required) -PathType Leaf)) { throw "Missing $required in GodotSteam directory" }
    }
} elseif ((Test-Path -LiteralPath $build) -and (Get-ChildItem -LiteralPath $build -File | Where-Object { $_.Name -match '^(libgodotsteam|steam_appid|steam_api|libsteam_api)' })) {
    throw 'Choose a separate OutputDirectory for non-Steam builds'
}
if ($DiscordId -and $DiscordId -notmatch '^[1-9][0-9]{16,19}$') { throw 'Invalid public Discord application ID' }
if ($DiscordId -and !$Go) { $Go = (Get-Command go -ErrorAction Stop).Source }
if ($DirectoryUrl -and $DirectoryUrl -notmatch '^wss://[A-Za-z0-9.-]+(:[0-9]{1,5})?/?$') {
    throw 'Release directory needs a wss:// host without credentials, query parameters or path'
}
if ($DirectoryCA -and !$DirectoryUrl) { throw 'A directory URL is required with a CA certificate' }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$source = Join-Path $root 'prototype'
$work = Join-Path $Tools 'package'
$templates = Join-Path $work 'editor_data/export_templates/4.8.stable'
$editorName = 'Godot_v4.8-stable_win64_console.exe'
$editor = Join-Path $work $editorName
$platforms = [ordered]@{
    Windows = @('windows_release_x86_64.exe','Priliv.exe')
    Linux = @('linux_release.x86_64','Priliv.x86_64')
}
if ($Target -ne 'Both') {
    $platforms = @{ $Target = $platforms[$Target] }
}
New-Item -ItemType Directory -Path $templates,$build -Force | Out-Null
# Keep editor settings and release templates in the local tool cache.
New-Item -ItemType File -Path (Join-Path $work '_sc_') -Force | Out-Null
foreach ($name in @($editorName,'Godot_v4.8-stable_win64.exe')) {
    $file = Get-Item -LiteralPath (Join-Path $Tools $name)
    $cached = Get-Item -LiteralPath (Join-Path $work $name) -ErrorAction SilentlyContinue
    if (!$cached -or $cached.Length -ne $file.Length -or $cached.LastWriteTimeUtc -ne $file.LastWriteTimeUtc) {
        Copy-Item -LiteralPath $file.FullName -Destination $work -Force
    }
}
foreach ($pair in $platforms.Values) {
    Copy-Item -LiteralPath (Join-Path $Tools $pair[0]) -Destination $templates -Force
}
# Stage only the game project, never the editor cache, the tools or the test scripts.
$stage = Join-Path $work ('stage-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
Get-ChildItem -LiteralPath $source -Force | Where-Object { $_.Name -notin '.godot','.git','addons','steam_appid.txt','override.cfg','export_credentials.cfg' } |
    Copy-Item -Recurse -Destination $stage
$addons = Join-Path $source 'addons'
if ((Test-Path -LiteralPath $addons) -or $SteamAddon) {
    $targetAddons = (New-Item -ItemType Directory -Path (Join-Path $stage 'addons') -Force).FullName
    if (Test-Path -LiteralPath $addons) {
        Get-ChildItem -LiteralPath $addons | Where-Object { $_.Name -ne 'godotsteam' } |
            Copy-Item -Recurse -Destination $targetAddons
    }
    if ($SteamAddon) {
        Copy-Item -LiteralPath $SteamAddon -Destination (Join-Path $targetAddons 'godotsteam') -Recurse
    }
}
# Inject only public connection data into this throwaway export stage.
$extra = @('', '[tide]')
if ($DirectoryUrl) {
    $extra += 'directory/url="' + $DirectoryUrl + '"'
    if ($DirectoryCA) {
        $cert = (Get-Content -Raw -LiteralPath $DirectoryCA -Encoding ascii).Trim()
        if ($cert -notmatch '\A-----BEGIN CERTIFICATE-----\r?\n[A-Za-z0-9+/=\r\n]+-----END CERTIFICATE-----\z') {
            throw 'Expected exactly one public PEM certificate'
        }
        $extra += 'directory/ca="' + ($cert -replace '\r?\n','\n') + '\n"'
    }
}
if ($DiscordId) { $extra += 'discord/application_id="' + $DiscordId + '"' }
if ($SteamAddon) { $extra += "steam/application_id=$SteamAppId" }
if ($extra.Count -gt 2) {
    [IO.File]::AppendAllText((Join-Path $stage 'project.godot'), ($extra -join "`n") + "`n", $utf8)
}
function Invoke-PrilivEditor([string[]]$Arguments, [string]$Step) {
    $log = Join-Path $stage ($Step + '.log')
    $all = & $editor --headless --quiet --path $stage --log-file $log @Arguments 2>&1
    $status = $LASTEXITCODE
    $bad = @($all | Where-Object { "$_" -match 'SCRIPT ERROR:|ERROR:|Parse Error:|Failed to load' })
    if ($status -ne 0 -or $bad.Count) {
        $all | Select-Object -Last 35 | ForEach-Object { Write-Host $_ }
        throw "Godot failed at $Step ($status). See $log"
    }
}
# Capture notices for the exact engine version being distributed.
$lic = Join-Path $work 'engine_licenses.gd'
@'
extends SceneTree
func _init():
    var out = FileAccess.open("res://godot-notices.txt", FileAccess.WRITE)
    out.store_line("Godot Engine / https://godotengine.org")
    out.store_line(Engine.get_license_text())
    out.store_line("Third-party components distributed with Godot")
    for component in Engine.get_copyright_info():
        out.store_line("\n" + component.name)
        for part in component.parts:
            out.store_line("License: " + str(part.license))
            for notice in part.copyright:
                out.store_line("Copyright: " + str(notice))
    var texts = Engine.get_license_info()
    for key in texts:
        out.store_line("\n" + str(key) + "\n\n" + str(texts[key]))
    out.close()
    quit()
'@ | Set-Content -LiteralPath $lic -Encoding Ascii
Invoke-PrilivEditor @('--script',$lic) 'notices'
# Export the same artwork for launchers and desktop shortcuts.
Copy-Item -LiteralPath (Join-Path $stage 'art/priliv.png') -Destination (Join-Path $build 'Priliv.png') -Force
if ($platforms.Contains('Windows')) {
    Invoke-PrilivEditor @('--script',(Join-Path $PSScriptRoot 'app_icon.gd'),'--',(Join-Path $build 'Priliv.ico')) 'app-icon'
}
$projectSettings = Get-Content -LiteralPath (Join-Path $source 'project.godot') -Encoding UTF8 -Raw
$gameName = [regex]::Match($projectSettings, 'config/name="([^"]+)"').Groups[1].Value
$notices = @("$gameName / Original game and artwork", (Get-Content -LiteralPath (Join-Path $root 'LICENSE') -Raw -Encoding UTF8), (Get-Content -LiteralPath (Join-Path $stage 'godot-notices.txt') -Raw -Encoding UTF8))
foreach ($font in Get-ChildItem -LiteralPath (Join-Path $source 'fonts') -Filter '*.txt') {
    $notices += Get-Content -LiteralPath $font.FullName -Raw -Encoding UTF8
}
if ($SteamAddon) {
    $notices += 'GodotSteam / https://godotsteam.com/'
    $notices += Get-Content -LiteralPath (Join-Path $SteamAddon 'license.md') -Raw -Encoding UTF8
    $notices += 'Steamworks SDK and runtime are provided by Valve under separate terms.'
}
if ($Go) {
    $compiler = (Get-Command $Go -CommandType Application -ErrorAction Stop).Source
    $goRoot = & $compiler env GOROOT
    if ($LASTEXITCODE -ne 0) { throw 'Go toolchain not available' }
    $notices += 'Go runtime / https://go.dev/'
    $notices += (Get-Content -LiteralPath (Join-Path $goRoot 'LICENSE') -Raw -Encoding UTF8)
    Push-Location -LiteralPath (Join-Path $PSScriptRoot 'discord')
    $previous = @($env:GOOS, $env:GOARCH, $env:CGO_ENABLED)
    try {
        $env:GOARCH = 'amd64'
        $env:CGO_ENABLED = '0'
        foreach ($platform in $platforms.Keys) {
            $env:GOOS = $platform.ToLowerInvariant()
            $rpc = if ($env:GOOS -eq 'windows') { 'tide-rpc.exe' } else { 'tide-rpc' }
            & $compiler build -trimpath -buildvcs=false -ldflags '-s -w' -o (Join-Path $build $rpc) .
            if ($LASTEXITCODE -ne 0) { throw "Failed to compile the Discord helper for $platform" }
        }
    } finally {
        $env:GOOS, $env:GOARCH, $env:CGO_ENABLED = $previous
        Pop-Location
    }
}
[System.IO.File]::WriteAllText((Join-Path $build 'LICENSES.txt'), ($notices -join ([Environment]::NewLine * 2)), $utf8)
Write-Host 'Importing assets...'
Invoke-PrilivEditor @('--import') 'import'
foreach ($name in $platforms.Keys) {
    $pair = $platforms[$name]
    # Never pick up a dependency from a previous export.
    $exportDir = (New-Item -ItemType Directory -Path (Join-Path $work ("out-" + $stage.Split([IO.Path]::DirectorySeparatorChar)[-1] + "-" + $name)) -Force).FullName
    $tempOut = Join-Path $exportDir $pair[1]
    Invoke-PrilivEditor @('--export-release',$name,$tempOut) $name
    $file = Get-Item -LiteralPath $tempOut
    if ($file.Length -le (Get-Item -LiteralPath (Join-Path $templates $pair[0])).Length) {
        throw "Missing embedded PCK in $tempOut"
    }
    if ($SteamAddon) {
        $runtime = if ($name -eq 'Windows') { 'steam_api64.dll' } else { 'libsteam_api.so' }
        $native = if ($name -eq 'Windows') { 'libgodotsteam.windows.template_release.x86_64.dll' } else { 'libgodotsteam.linux.template_release.x86_64.so' }
        foreach ($lib in $native, $runtime) {
            Copy-Item -LiteralPath (Join-Path $exportDir $lib) -Destination $build -Force
        }
    }
    Copy-Item -LiteralPath $file.FullName -Destination $build -Force
    Write-Host "$name exported: $($file.Name) ($($file.Length) bytes)"
}

