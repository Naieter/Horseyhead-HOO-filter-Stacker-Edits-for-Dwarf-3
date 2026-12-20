<#
.SYNOPSIS
  DWARF 3 tele frames -> stacked, edited images, using Siril only.
  Duo-band (HO) frames -> Natural Ha and HOO.  VIS (broadband) frames -> natural colour.

.DESCRIPTION
  1. Copies the light frames out of one or more DWARF_RAW_TELE_* folders into
     <Project>\lights_HO and <Project>\lights_VIS, by the filter in each file name
     (skipping the DWARF's failed_ frames unless -IncludeFailed).
  2. Copies the DWARF's own tele dark for that exposure/gain from CALI_FRAME into
     <Project>\dark\dark.fits.
  3. Runs the Siril scripts with siril-cli for each filter that has frames. Works offline.
       HO : 1_stack, 2_prepare, 3_natural_ha, 4_hoo   -> final_NaturalHa.*, final_HOO.*
       VIS: VIS_1_stack, VIS_2_prepare, VIS_3_color   -> final_VIS.*
  Outputs are .tif 16-bit, .png, .jpg and .fit 32-bit. Logs go to <Project>\logs.

.EXAMPLE
  .\process_dwarf.ps1 -Source "E:\Astronomy\DWARF_RAW_TELE_Barnard 33_EXP_60_GAIN_60_2026-12-06-23-52-51-067" -Project D:\Astro\Horsehead

.EXAMPLE
  # Several sessions of the same target, same exposure and gain (HO and VIS sessions may be mixed)
  .\process_dwarf.ps1 -Source "E:\Astronomy\DWARF_RAW_TELE_A;E:\Astronomy\DWARF_RAW_TELE_B" -Project D:\Astro\Horsehead

.EXAMPLE
  # Only the broadband frames
  .\process_dwarf.ps1 -Source "E:\Astronomy\DWARF_RAW_TELE_A" -Project D:\Astro\M42 -Filter VIS

.EXAMPLE
  # Frames already sorted into <Project>\lights_HO / lights_VIS and <Project>\dark\dark.fits: just run Siril
  .\process_dwarf.ps1 -Project D:\Astro\Horsehead

.EXAMPLE
  # Re-run only the edits (step 3 onward) after changing a script
  .\process_dwarf.ps1 -Project D:\Astro\Horsehead -From 3
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string[]]$Source,
    [Parameter(Mandatory = $true)][string]$Project,
    [ValidateSet('Auto', 'HO', 'VIS')][string]$Filter = 'Auto',
    [switch]$IncludeFailed,
    [string]$Dark,
    [string]$Siril,
    [ValidateRange(1, 4)][int]$From = 1
)
$ErrorActionPreference = 'Stop'
# Several sessions may also be given as one string separated by ';' (needed with powershell -File)
if ($Source) { $Source = @($Source | ForEach-Object { $_ -split ';' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

$chains = [ordered]@{
    HO  = @('1_stack', '2_prepare', '3_natural_ha', '4_hoo')
    VIS = @('VIS_1_stack', 'VIS_2_prepare', 'VIS_3_color')
}
$wanted = if ($Filter -eq 'Auto') { @('HO', 'VIS') } else { @($Filter) }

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
    if (-not $Dark) {
        # Every session must share one exposure/gain, since one dark serves them all
        $settings = foreach ($src in $Source) {
            if (-not (Test-Path -LiteralPath $src)) { throw "Source folder not found: $src" }
            $info = Get-Content -LiteralPath (Join-Path $src 'shotsInfo.json') -Raw | ConvertFrom-Json
            [pscustomobject]@{ exp = [double]$info.exp; gain = $info.gain }
        }
        $distinct = @($settings | Sort-Object exp, gain -Unique)
        if ($distinct.Count -gt 1) {
            throw "The source folders use different exposure/gain ($(($distinct | ForEach-Object { "$($_.exp)s gain $($_.gain)" }) -join ', ')). Process each setting separately, or pass one dark with -Dark."
        }
        $cali = Join-Path (Split-Path $Source[0] -Parent) 'CALI_FRAME\dark\cam_0'
        $exp = $distinct[0].exp.ToString('F6', [Globalization.CultureInfo]::InvariantCulture)
        $pattern = "dark_exp_${exp}_gain_$($distinct[0].gain)_*.fits"
        $match = Get-ChildItem -Path $cali -Filter $pattern -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $match) { throw "No DWARF dark matching $pattern in $cali. Pass one with -Dark." }
        $Dark = $match.FullName
    }

    $copied = @{ HO = 0; VIS = 0 }; $ignored = @{ HO = 0; VIS = 0 }; $skippedFailed = 0
    foreach ($src in $Source) {
        if (-not (Test-Path -LiteralPath $src)) { throw "Source folder not found: $src" }
        foreach ($f in Get-ChildItem -LiteralPath $src -Filter *.fits -File) {
            if ($f.Name -like 'stacked*') { continue }
            if ($f.Name -match '_HO_') { $flt = 'HO' } elseif ($f.Name -match '_VIS_') { $flt = 'VIS' } else { continue }
            if ($wanted -notcontains $flt) { $ignored[$flt]++; continue }
            if ($f.Name -like 'failed_*' -and -not $IncludeFailed) { $skippedFailed++; continue }
            $lights = Join-Path $Project "lights_$flt"
            New-Item -ItemType Directory -Force -Path $lights | Out-Null
            Copy-Item -LiteralPath $f.FullName -Destination $lights -Force
            $copied[$flt]++
        }
    }
    foreach ($flt in $wanted) { if ($copied[$flt]) { Write-Host "Copied $($copied[$flt]) $flt frames to $(Join-Path $Project "lights_$flt")" } }
    Write-Host "Skipped $skippedFailed failed_ frames (use -IncludeFailed to keep them)."
    foreach ($flt in 'HO', 'VIS') { if ($ignored[$flt]) { Write-Host "Note: $($ignored[$flt]) $flt frames were not used because of -Filter $Filter." } }
    if (($copied.Values | Measure-Object -Sum).Sum -eq 0) { throw "No $($wanted -join '/') light frames found in the source folder(s)." }


}
if ($Dark) {
    if (-not (Test-Path -LiteralPath $Dark -PathType Leaf)) { throw "-Dark must be a .fits file: $Dark" }
    New-Item -ItemType Directory -Force -Path (Join-Path $Project 'dark') | Out-Null
    Copy-Item -LiteralPath $Dark -Destination (Join-Path $Project 'dark\dark.fits') -Force
    Write-Host "Dark: $Dark"
}

# Which filters to process: those wanted that have frames (step 1) or a stack (later steps)
$run = @($wanted | Where-Object {
    if ($From -eq 1) { Get-ChildItem (Join-Path $Project "lights_$_") -Filter *.fits -ErrorAction SilentlyContinue | Select-Object -First 1 }
    else { Test-Path (Join-Path $Project "stacked_$_.fit") }
})
if (-not $run) { throw "Nothing to process: no frames in $Project\lights_$($wanted -join ' / lights_')." }
if ($From -eq 1 -and -not (Test-Path (Join-Path $Project 'dark\dark.fits'))) { throw "Missing $Project\dark\dark.fits" }

# ---- 1-4. Run the Siril scripts ----
$logs = Join-Path $Project 'logs'
New-Item -ItemType Directory -Force -Path $logs | Out-Null
foreach ($flt in $run) {
    $steps = $chains[$flt]
    for ($n = $From; $n -le $steps.Count; $n++) {
        $name = $steps[$n - 1]
        $script = Join-Path $PSScriptRoot "$name.ssf"
        $log = Join-Path $logs "$name.log"
        Write-Host "$flt step $n of $($steps.Count): $name  (log: $log)"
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
        if ($n -eq 1) {
            Select-String -LiteralPath $log -Pattern 'images have been stacked' | Select-Object -Last 1 | ForEach-Object { Write-Host "  $($_.Line -replace '^log: ', '')" }
        }
    }
}

Write-Host ""
Write-Host "Finished. Results in ${Project}:"
Get-ChildItem -Path $Project -Filter 'final_*' | ForEach-Object { Write-Host ("  {0,-24} {1,8:n1} MB" -f $_.Name, ($_.Length / 1MB)) }
