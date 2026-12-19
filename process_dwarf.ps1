<#
.SYNOPSIS
  DWARF 3 duo-band (HO) frames -> stacked, edited Natural Ha and HOO images, using Siril only.

.DESCRIPTION
  1. Copies the HO light frames out of one or more DWARF_RAW_TELE_* folders into
     <Project>\lights_HO (skipping the DWARF's failed_ frames unless -IncludeFailed).
  2. Copies the DWARF's own tele dark for that exposure/gain from CALI_FRAME into
     <Project>\dark\dark.fits.
  3. Runs the four Siril scripts in order with siril-cli. Works offline.
  Outputs in <Project>: final_NaturalHa.* and final_HOO.* (.tif 16-bit, .png, .jpg, .fit 32-bit).
  Logs for each step go to <Project>\logs.

.EXAMPLE
  .\process_dwarf.ps1 -Source "E:\Astronomy\DWARF_RAW_TELE_Barnard 33_EXP_60_GAIN_60_2026-12-06-23-52-51-067" -Project D:\Astro\Horsehead

.EXAMPLE
  # Several sessions of the same target, same exposure and gain
  .\process_dwarf.ps1 -Source "E:\Astronomy\DWARF_RAW_TELE_A;E:\Astronomy\DWARF_RAW_TELE_B" -Project D:\Astro\Horsehead

.EXAMPLE
  # Frames already sorted into <Project>\lights_HO and <Project>\dark\dark.fits: just run Siril
  .\process_dwarf.ps1 -Project D:\Astro\Horsehead

.EXAMPLE
  # Re-run only the edits (steps 3 and 4) after changing a script
  .\process_dwarf.ps1 -Project D:\Astro\Horsehead -From 3
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string[]]$Source,
    [Parameter(Mandatory = $true)][string]$Project,
    [switch]$IncludeFailed,
    [string]$Dark,
    [string]$Siril,
    [ValidateRange(1, 4)][int]$From = 1
)
$ErrorActionPreference = 'Stop'
# Several sessions may also be given as one string separated by ';' (needed with powershell -File)
if ($Source) { $Source = @($Source | ForEach-Object { $_ -split ';' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

# ---- Find siril-cli ----
if (-not $Siril) {
    $cmd = Get-Command siril-cli -ErrorAction SilentlyContinue
    if ($cmd) { $Siril = $cmd.Source }
    else { $Siril = Join-Path $env:ProgramFiles 'Siril\bin\siril-cli.exe' }
}
if (-not (Test-Path $Siril)) { throw "siril-cli.exe not found. Pass its path with -Siril." }

New-Item -ItemType Directory -Force -Path $Project | Out-Null
$Project = (Resolve-Path $Project).Path

# ---- 0. Gather frames and dark ----
if ($Source) {
    $lights = Join-Path $Project 'lights_HO'
    New-Item -ItemType Directory -Force -Path $lights | Out-Null
    $copied = 0; $skippedFailed = 0; $vis = 0
    foreach ($src in $Source) {
        if (-not (Test-Path $src)) { throw "Source folder not found: $src" }
        foreach ($f in Get-ChildItem -LiteralPath $src -Filter *.fits -File) {
            if ($f.Name -like 'stacked*') { continue }
            if ($f.Name -match '_VIS_') { $vis++; continue }
            if ($f.Name -notmatch '_HO_') { continue }
            if ($f.Name -like 'failed_*' -and -not $IncludeFailed) { $skippedFailed++; continue }
            Copy-Item -LiteralPath $f.FullName -Destination $lights -Force
            $copied++
        }
    }
    Write-Host "Copied $copied HO frames to $lights (skipped $skippedFailed failed_ frames)."
    if ($vis) { Write-Host "Note: $vis VIS (broadband) frames were found and not used: this pipeline is for the duo-band filter." }
    if ($copied -eq 0) { throw "No HO light frames found in the source folder(s)." }

    if (-not $Dark) {
        $info = Get-Content -LiteralPath (Join-Path $Source[0] 'shotsInfo.json') -Raw | ConvertFrom-Json
        $cali = Join-Path (Split-Path $Source[0] -Parent) 'CALI_FRAME\dark\cam_0'
        $exp = ([double]$info.exp).ToString('F6', [Globalization.CultureInfo]::InvariantCulture)
        $pattern = "dark_exp_${exp}_gain_$($info.gain)_*.fits"
        $match = Get-ChildItem -Path $cali -Filter $pattern -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $match) { throw "No DWARF dark matching $pattern in $cali. Pass one with -Dark." }
        $Dark = $match.FullName
    }
}
if ($Dark) {
    if (-not (Test-Path -LiteralPath $Dark -PathType Leaf)) { throw "-Dark must be a .fits file: $Dark" }
    New-Item -ItemType Directory -Force -Path (Join-Path $Project 'dark') | Out-Null
    Copy-Item -LiteralPath $Dark -Destination (Join-Path $Project 'dark\dark.fits') -Force
    Write-Host "Dark: $Dark"
}
if ($From -eq 1) {
    if (-not (Test-Path (Join-Path $Project 'dark\dark.fits'))) { throw "Missing $Project\dark\dark.fits" }
    if (-not (Get-ChildItem (Join-Path $Project 'lights_HO') -Filter *.fits -ErrorAction SilentlyContinue)) { throw "No frames in $Project\lights_HO" }
}

# ---- 1-4. Run the Siril scripts ----
$logs = Join-Path $Project 'logs'
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$steps = '1_stack', '2_prepare', '3_natural_ha', '4_hoo'
for ($n = $From; $n -le 4; $n++) {
    $name = $steps[$n - 1]
    $script = Join-Path $PSScriptRoot "$name.ssf"
    $log = Join-Path $logs "$name.log"
    Write-Host "Step $n of 4: $name  (log: $log)"
    $start = Get-Date
    Start-Process -FilePath $Siril -ArgumentList @('-d', "`"$Project`"", '-s', "`"$script`"") `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err" -NoNewWindow -Wait
    if (Test-Path "$log.err") { Get-Content "$log.err" | Add-Content $log; Remove-Item "$log.err" }
    $ok = Select-String -LiteralPath $log -Pattern 'Script execution finished successfully' -Quiet
    if (-not $ok) {
        Get-Content -LiteralPath $log | Select-String -Pattern 'error' | Select-Object -Last 5 | ForEach-Object { Write-Host "  $_" }
        throw "Siril step $name failed. Full log: $log"
    }
    Write-Host ("  done in {0:n1} min" -f ((Get-Date) - $start).TotalMinutes)
    if ($name -eq '1_stack') {
        Select-String -LiteralPath $log -Pattern 'images have been stacked' | Select-Object -Last 1 | ForEach-Object { Write-Host "  $($_.Line -replace '^log: ', '')" }
    }
}

Write-Host ""
Write-Host "Finished. Results in ${Project}:"
Get-ChildItem -Path $Project -Filter 'final_*' | ForEach-Object { Write-Host ("  {0,-24} {1,8:n1} MB" -f $_.Name, ($_.Length / 1MB)) }
