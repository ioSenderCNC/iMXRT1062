# Builds a new machine file for every board, and a few with more options on. For CI; about two minutes each.
param([int]$Part = 0, [int]$Parts = 1)

$root = Split-Path $PSScriptRoot
. (Join-Path $PSScriptRoot 'toolchain.ps1')
$tc = Get-Toolchain
$jobs = @(& $tc.Python "$PSScriptRoot/machine.py" boards | ForEach-Object { , @($_, '') })
$jobs += , @('BOARD_CNC_BOOSTERPACK', '')
$jobs += , @('T41U5XBB', "network = ethernet`nsd-card = yes`nhttp = yes`nwebdav = yes`nssdp = yes`nmqtt = yes`nweb-ui = 3")
$jobs += , @('T41U5XBB', "axes = 4`nganged = Y`nspindle = HUANYANG1 PWM0`nkeypad = i2c`nmacros = both`neeprom = 16`nfans = yes`nfeed-override = yes")
$jobs += , @('T41BB5X Pro', "spindle-sync = yes`nauto-square = Y`nmpg = command`nrgb-leds = command`nplasma = yes`nservo = yes`nbltouch = yes`nevent-outputs = yes")
$jobs += , @('T41U5XBB', "encoder = yes`nbluetooth = hc-05`nodometer = yes`nlaser-coolant = yes`nlaser-overdrive = yes`nlaser-clusters = yes`nopenpnp = yes`nembroidery = yes`nsd-card = yes`ntool-table = yes`nmcp3221 = yes`nmcp4725 = yes`npca9654e = yes")

$bad = 0
for ($i = 0; $i -lt $jobs.Count; $i++) {
    if ($i % $Parts -ne $Part) { continue }
    $board, $options = $jobs[$i]
    $file = "$root/machines/ci-$i.ini"
    & $tc.Python "$PSScriptRoot/machine.py" new "ci-$i" --board $board | Out-Null
    foreach ($line in ($options -split "`n" | Where-Object { $_ })) {
        $name = ($line -split ' = ')[0]
        $text = [regex]::Replace([IO.File]::ReadAllText($file), "(?m)^#?$name = .*$", $line)
        [IO.File]::WriteAllText($file, $text)
    }
    $log = & "$root/build.ps1" -Machine "ci-$i" 2>&1 | Out-String
    $ok = $LASTEXITCODE -eq 0
    Write-Host ('{0}  {1}  {2}' -f $(if ($ok) { 'ok    ' } else { 'FAILED' }), $board, ($options -replace "`n", ', '))
    if (-not $ok) {
        $bad++
        $log -split "`n" | Where-Object { $_ -match 'error|Error|undefined|line \d' } | Select-Object -First 12 | Write-Host
    }
    Remove-Item $file, "$root/build-ci-$i" -Recurse -Force
}
Remove-Item "$root/machines/.selected" -ErrorAction SilentlyContinue
exit [Math]::Min($bad, 1)
