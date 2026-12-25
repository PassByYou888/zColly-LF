# Build the zColly-LF Pascal demos (Windows PowerShell)
# Usage:
#   $env:Z_CORE_DIR = "<directory holding Z.Core.pas and other Z core units>"
#   powershell -File demos\pascal\build_demo.ps1
# Optional: -Lazbuild "<path to lazbuild.exe>", or set LAZBUILD / FPC / DCC64_RSVARS.
# Z core units are copied into demos\pascal\Temp\zcore at build time and are not committed.
param(
    [string]$Lazbuild = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = Split-Path -Parent (Split-Path -Parent $root)

if (-not $Lazbuild) {
    if ($env:LAZBUILD) { $Lazbuild = $env:LAZBUILD }
    else {
        $candidate = Get-ChildItem -Path (Join-Path $env:ProgramFiles 'lazarus') -Filter 'lazbuild.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($candidate) { $Lazbuild = $candidate.FullName }
        else { $cmd = Get-Command lazbuild.exe -ErrorAction SilentlyContinue; if ($cmd) { $Lazbuild = $cmd.Source } }
    }
}
if (-not $Lazbuild) { throw 'lazbuild.exe not found; pass -Lazbuild or set LAZBUILD.' }

$fpc = $env:FPC
if (-not $fpc) {
    $fpc = Join-Path (Split-Path $Lazbuild -Parent) 'fpc\3.2.2\bin\x86_64-win64\fpc.exe'
    if (-not (Test-Path $fpc)) {
        $cmd = Get-Command fpc.exe -ErrorAction SilentlyContinue
        if ($cmd) { $fpc = $cmd.Source }
    }
}

if (-not (Test-Path "$root\Temp\zcore\Z.Core.pas")) {
    $src = $env:Z_CORE_DIR
    if (-not $src -or -not (Test-Path $src)) { throw 'Set Z_CORE_DIR to the folder containing Z.Core.pas before building.' }
    Write-Host "Sync Z core units from $src to $root\Temp\zcore ..."
    New-Item -ItemType Directory -Force -Path "$root\Temp\zcore" | Out-Null
    Copy-Item (Join-Path $src '*.pas'), (Join-Path $src '*.inc') "$root\Temp\zcore" -Force
    if (Test-Path "$src\Z.MD5_64.obj") { Copy-Item "$src\Z.MD5_*.obj" "$root\Temp\zcore\" -Force }
}
Copy-Item "$repo\clients\pascal\Colly.*.pas" "$root\Common\" -Force
Copy-Item "$repo\clients\pascal\lf\*.pas" "$root\Common\lf\" -Force

if (Test-Path "$repo\deploy") {
    New-Item -ItemType Directory -Force -Path "$root\Binary" | Out-Null
    Get-ChildItem "$repo\deploy\*.dll" | ForEach-Object {
        if (-not (Test-Path "$root\Binary\$($_.Name)")) { Copy-Item $_.FullName "$root\Binary\" }
    }
}

$projects = @(
    '_1529_zColly_SiteMapper\_1529_zColly_SiteMapper.lpi',
    '_1530_zColly_CatalogCollector\_1530_zColly_CatalogCollector.lpi',
    '_1531_zColly_PriceMonitor\_1531_zColly_PriceMonitor.lpi',
    '_1532_zColly_QuoteExtractor\_1532_zColly_QuoteExtractor.lpi',
    '_1533_zColly_PaginationHarvester\_1533_zColly_PaginationHarvester.lpi',
    '_1534_zColly_LinkAuditor\_1534_zColly_LinkAuditor.lpi',
    '_1535_zColly_SeoInspector\_1535_zColly_SeoInspector.lpi',
    '_1536_zColly_RobotsChecker\_1536_zColly_RobotsChecker.lpi',
    '_1537_zColly_SitemapBuilder\_1537_zColly_SitemapBuilder.lpi',
    '_1538_zColly_ContactExtractor\_1538_zColly_ContactExtractor.lpi',
    '_1539_zColly_PoliteBench\_1539_zColly_PoliteBench.lpi',
    '_1589_zColly_NewsDigest\_1589_zColly_NewsDigest.lpi',
    '_1590_zColly_PageHealthBoard\_1590_zColly_PageHealthBoard.lpi',
    '_1591_zColly_PageReader\_1591_zColly_PageReader.lpi'
)
Push-Location $root
try {
    foreach ($p in $projects) {
        & $Lazbuild $p | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "lazbuild failed: $p" }
    }
    if ($fpc -and (Test-Path $fpc)) {
        New-Item -ItemType Directory -Force -Path "$root\Temp\dcu\_1528_zColly_AllInOne" | Out-Null
        & $fpc '-Mdelphi' '-FuCommon' '-FuCommon\lf' '-FuTemp\zcore' '-FUTemp\dcu\_1528_zColly_AllInOne' '-oBinary\_1528_zColly_AllInOne.exe' '_1528_zColly_AllInOne\zColly_AllInOne.lpr' | Out-Host
        if ($LASTEXITCODE -ne 0) { throw 'fpc failed: 1528 AllInOne CLI' }
    }
    $rsvars = $env:DCC64_RSVARS
    if (-not $rsvars) {
        $studioRoot = Join-Path ${env:ProgramFiles(x86)} 'Embarcadero\Studio'
        if (Test-Path $studioRoot) {
            $found = Get-ChildItem $studioRoot -Recurse -Filter 'rsvars.bat' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { $rsvars = $found.FullName }
        }
    }
    if ($rsvars -and (Test-Path $rsvars) -and (Test-Path "$root\_1540_zColly_DelphiCompat\zColly_Compat.dpr")) {
        $dpr = Join-Path $root '_1540_zColly_DelphiCompat'
        New-Item -ItemType Directory -Force -Path "$root\Temp\dcu\_1540_zColly_DelphiCompat" | Out-Null
        $cmd = 'call "' + $rsvars + '" >nul && cd /d "' + $dpr + '" && dcc64 -B -Q -U"..\Common;..\Common\lf;..\Temp\zcore" -I"..\Common;..\Common\lf;..\Temp\zcore" -NSSystem -E"..\Binary" -NU"..\Temp\dcu\_1540_zColly_DelphiCompat" zColly_Compat.dpr'
        cmd /c $cmd
        if ($LASTEXITCODE -ne 0) { throw 'dcc64 failed: 1540 Delphi compatibility demo' }
    }
    Write-Host 'BUILD OK: 1528 CLI + 1529-1539 Lazarus/FPC' -NoNewline
    if ($rsvars -and (Test-Path $rsvars)) { Write-Host ', 1540 Delphi' } else { Write-Host ' (Delphi toolchain not found, 1540 skipped)' }
} finally {
    Pop-Location
}