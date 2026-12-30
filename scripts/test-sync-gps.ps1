# Offline tests. No real adb or location requests.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\sync-gps.ps1"
function Expect-Failure([scriptblock]$Action, [string]$Pattern) {
    try { & $Action } catch {
        if ($_.Exception.Message -like $Pattern) { return }
        throw
    }
    throw "Expected failure matching $Pattern"
}
$devices = @('phone123 device', 'emulator-5556 offline', 'emulator-5554 device')
Expect-Failure { Select-Emulator $devices 'phone123' } '*not online*'
Expect-Failure { Select-Emulator @('emulator-5556 offline') } '*Start an Android*'
$multiple = $devices + 'emulator-5558 device'
Expect-Failure { Select-Emulator $multiple } '*-Serial*'
if ((Select-Emulator $multiple 'emulator-5558') -ne 'emulator-5558') { throw 'Wrong serial' }

$point = @{ Longitude = 31.25; Latitude = 30.125 }
$fix = @{ Point = @{ Position = $point }; Timestamp = [DateTimeOffset]::UtcNow.AddMinutes(-2)
          PositionSource = 'WiFi'; Accuracy = 30 }
Expect-Failure { Format-EmulatorFix $fix } '*stale*'
$fix.Timestamp = [DateTimeOffset]::UtcNow
$fix.PositionSource = 'Default'
Expect-Failure { Format-EmulatorFix $fix } '*default*'
$fix.PositionSource = 'WiFi'
foreach ($bad in @(91.0, [double]::NaN, $null)) {
    $point.Latitude = $bad
    Expect-Failure { Format-EmulatorFix $fix } '*Invalid*'
}
$point.Latitude = 30.125
function Find-Adb { 'Invoke-FakeAdb' }
function Get-WindowsFix {
    if ($script:denied) { throw 'Location denied' }
    return $fix
}
function Invoke-FakeAdb {
    $script:LASTEXITCODE = 0
    switch ($args -join ' ') {
        'devices' { return $devices }
        '-s emulator-5554 shell getprop sys.boot_completed' { return '1' }
        '-s emulator-5554 shell cmd location is-location-enabled' { return $script:enabled }
        '-s emulator-5554 emu geo fix 31.250000 30.125000' { $script:sent++; return $script:reply }
        default { throw "Unexpected adb command: $args" }
    }
}
$script:enabled = 'false'
$script:sent = 0
Expect-Failure { Invoke-GpsSync } '*Android Location*'
$script:enabled = 'true'
$script:denied = $true
Expect-Failure { Invoke-GpsSync } '*Location denied*'
$Check = $true
Invoke-GpsSync
if ($script:sent -ne 0) { throw 'Unexpected GPS transmission' }
$Check = $false
$script:denied = $false
$script:reply = 'OK'
$original = [Threading.Thread]::CurrentThread.CurrentCulture
try {
    [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('fr-FR')
    Invoke-GpsSync
    $script:reply = 'KO'
    Expect-Failure { Invoke-GpsSync } '*did not confirm*'
} finally {
    [Threading.Thread]::CurrentThread.CurrentCulture = $original
}
if ($script:sent -ne 2) { throw 'Unexpected send count' }
Write-Host 'All offline GPS tests passed.'
