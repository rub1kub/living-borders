[CmdletBinding()]
param(
    [string]$Tools = (Join-Path $env:TEMP 'Godot_Isles'),
    [ValidateSet('Both','Windows','Linux')][string]$Target = 'Both'
)
# Requires Godot 4.8 stable x86_64 Windows (including console launcher) and the
# requested official release templates, extracted to $Tools. Run from PowerShell.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$build = Join-Path $root 'build'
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
Get-ChildItem -LiteralPath $source -Force | Where-Object { $_.Name -notin '.godot','.git' } |
    Copy-Item -Recurse -Destination $stage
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
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $build 'LICENSES.txt'), ($notices -join ([Environment]::NewLine * 2)), $utf8)
Write-Host 'Importing assets...'
Invoke-PrilivEditor @('--import') 'import'
foreach ($name in $platforms.Keys) {
    $pair = $platforms[$name]
    $tempOut = Join-Path $work $pair[1]
    Invoke-PrilivEditor @('--export-release',$name,$tempOut) $name
    $file = Get-Item -LiteralPath $tempOut
    if ($file.Length -le (Get-Item -LiteralPath (Join-Path $templates $pair[0])).Length) {
        throw "Missing embedded PCK in $tempOut"
    }
    Copy-Item -LiteralPath $file.FullName -Destination $build -Force
    Write-Host "$name exported: $($file.Name) ($($file.Length) bytes)"
}

