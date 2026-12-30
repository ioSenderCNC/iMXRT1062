<#
.SYNOPSIS
    Builds the firmware. Run setup.ps1 once first.

.DESCRIPTION
      Windows:      powershell -ExecutionPolicy Bypass -File build.ps1
      macOS/Linux:  ./build.sh

    The board and the options come from one file for each machine, machines/<name>.ini. To build for
    your own machine:

      build.ps1 -Boards                              lists the boards
      build.ps1 -New mymachine -Board "T41U5XBB"     writes machines/mymachine.ini: edit it
      build.ps1 -Machine mymachine                   builds it

    It remembers the machine, so after that build.ps1 alone, or Ctrl+Shift+B in VS Code, will do. The
    firmware is build/grblHAL.hex for the mega-v machine and build-<name>/grblHAL.hex for any other.

.PARAMETER Machine
    The machine to build for. Without it, the one from last time; at first, mega-v.

.PARAMETER New
    Writes a machine file with every option the board has, and builds nothing.

.PARAMETER Board
    The board for -New.

.PARAMETER Boards
    Lists the boards.

.PARAMETER Clean
    Delete the build folder first and build everything again.
#>
[CmdletBinding()]
param([string]$Machine, [string]$New, [string]$Board, [switch]$Boards, [switch]$Clean)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'scripts/toolchain.ps1')
$tc = Get-Toolchain
$source = $PSScriptRoot -replace '\\', '/'
$machinePy = "$source/scripts/machine.py"

$missing = @(Get-MissingTools $tc)
if ($missing) {
    Write-Host "Not set up yet. Missing: $($missing -join ', ')" -ForegroundColor Yellow
    Write-Host "Run $(if ($tc.OS -eq 'win') { 'setup.ps1' } else { './setup.sh' }) first." -ForegroundColor Yellow
    exit 1
}

if ($Boards) { & $tc.Python $machinePy boards; exit $LASTEXITCODE }
if ($New) {
    if (-not $Board) { Write-Host 'Say which board as well: -Board "name". The boards are:'; & $tc.Python $machinePy boards; exit 1 }
    & $tc.Python $machinePy new $New --board $Board
    if ($LASTEXITCODE -eq 0) { Write-Host "Then build it with  build.ps1 -Machine $New" }
    exit $LASTEXITCODE
}

$remembered = "$source/machines/.selected"
if (-not $Machine) {
    $Machine = 'mega-v'
    if (Test-Path $remembered) { $Machine = [IO.File]::ReadAllText($remembered).Trim() }
}
# Each machine has its own folder, so changing over does not build everything again.
$build = "$source/build-$Machine"
if ($Machine -eq 'mega-v') { $build = "$source/build" }
Write-Host "Machine: $Machine (machines/$Machine.ini)" -ForegroundColor Cyan

# PlatformIO does this too; doing it first gives a plain message when something in the file is wrong, and
# says which Teensy it is for.
& $tc.Python $machinePy generate $Machine --out "$build/machine"
if ($LASTEXITCODE -ne 0) { exit 1 }
$teensy = [IO.File]::ReadAllText("$build/machine/env.txt").Trim()
[IO.File]::WriteAllText($remembered, "$Machine`n")

if ($Clean -and (Test-Path "$build/pio")) { Remove-Item "$build/pio" -Recurse -Force }

# PlatformIO starts over when a source file appears, so this one, which the build writes, has to be there
# from the beginning or the second build would compile everything again.
$stampFile = "$source/grblHAL_Teensy4/src/build_stamp.h"
if (-not (Test-Path $stampFile)) { [IO.File]::WriteAllText($stampFile, "#pragma once`n") }

$env:GRBLHAL_MACHINE = $Machine
$env:PLATFORMIO_BUILD_DIR = "$build/pio"
$env:PLATFORMIO_SETTING_ENABLE_TELEMETRY = 'no'
$clock = [Diagnostics.Stopwatch]::StartNew()

& $tc.Pio run -d "$source/grblHAL_Teensy4" -e $teensy
if ($LASTEXITCODE -ne 0) { Write-Host 'The build failed; the first error above is the one to look at.' -ForegroundColor Red; exit 1 }

Copy-Item "$build/pio/$teensy/firmware.hex" "$build/grblHAL.hex"
Copy-Item "$build/pio/$teensy/firmware.elf" "$build/grblHAL.elf"
$hex = Get-Item "$build/grblHAL.hex"
$stamp = ''
if ([IO.File]::ReadAllText($stampFile) -match 'BUILD_TIMESTAMP "([^"]*)"') { $stamp = $Matches[1] }
Write-Host ''
Write-Host ("Built in {0:0} seconds: {1} ({2:N0} KB)" -f $clock.Elapsed.TotalSeconds, $hex.FullName, ($hex.Length / 1KB)) -ForegroundColor Green
Write-Host "  $stamp"
Write-Host 'To install it, open the file in the Teensy Loader (https://www.pjrc.com/teensy/loader.html) and press the button on the Teensy.'
exit 0
