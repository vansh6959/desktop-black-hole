# Builds build\BlackHole.exe with the installed Visual Studio Build Tools.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$out = Join-Path $root 'build'
New-Item -ItemType Directory -Force $out | Out-Null

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw 'Visual Studio C++ Build Tools not found' }

$lines = @('@echo off', "call `"$vs\VC\Auxiliary\Build\vcvars64.bat`" >nul || exit /b 1", "cd /d `"$out`"")
foreach ($s in 'VSMain', 'PSTrace', 'PSDisk', 'PSDown', 'PSUp', 'PSComposite', 'PSCopy', 'VSSprite', 'PSSprite', 'VSShard', 'PSShard', 'PSVoid', 'PSBend', 'VSDust', 'PSDust', 'PSDive', 'PSDiveShow', 'PSMirror', 'PSRide0', 'PSRide1', 'PSRide2', 'PSRide3', 'PSRide4', 'PSRide5', 'PSRide6', 'PSRide7', 'PSRide8', 'PSRide9', 'PSRideBlur', 'VSCity', 'VSCityShade', 'PSCity', 'PSCityLight', 'PSCityJoin', 'PSCityBlur', 'PSBulk', 'PSCosWorld', 'PSCosGiant', 'PSCosGalaxy', 'PSCosDeep', 'PSCosWeb', 'PSCosStar', 'PSCosEnd', 'PSCosNow', 'PSBirth') {
    $target = if ($s -like 'VS*') { 'vs_5_0' } else { 'ps_5_0' }
    $lines += "fxc /nologo /O3 /T $target /E $s /Fh $s.h ..\src\shaders.hlsl >nul || exit /b 1"
}
$lines += 'rc /nologo /fo sounds.res ..\src\sounds.rc || exit /b 1'
$lines += 'cl /nologo /std:c++20 /O2 /EHsc /W3 /MT /DUNICODE /D_UNICODE /I . ..\src\main.cpp sounds.res /Fe:BlackHole.exe /link /SUBSYSTEM:WINDOWS d3d11.lib dxgi.lib dcomp.lib user32.lib gdi32.lib comctl32.lib dwmapi.lib ole32.lib shell32.lib shlwapi.lib mfplat.lib mfreadwrite.lib mfuuid.lib /MANIFEST:EMBED || exit /b 1'
$bat = Join-Path $out 'build.cmd'
Set-Content $bat $lines -Encoding ascii
cmd /c $bat
if ($LASTEXITCODE) { throw "Build failed ($LASTEXITCODE)" }
Write-Host "Built $out\BlackHole.exe"
