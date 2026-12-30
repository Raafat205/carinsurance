# Windows PowerShell 5.1. Run through sync-gps.cmd from the repository root.
param(
    [ValidatePattern('^emulator-[0-9]+$')][string]$Serial,
    [switch]$Check
)

function Find-Adb {
    foreach ($root in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT,
                         "$env:LOCALAPPDATA\Android\Sdk", "$HOME\AppData\Local\Android\Sdk")) {
        if (!$root) { continue }
        $candidate = Join-Path $root 'platform-tools\adb.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    $tool = Get-Command adb.exe -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($tool) { return $tool.Source }
    throw 'Install Android SDK Platform-Tools and set ANDROID_HOME or add adb.exe to PATH.'
}

function Select-Emulator([string[]]$Devices, [string]$Requested) {
    $online = @(foreach ($line in $Devices) {
        if ($line -cmatch '^(emulator-[0-9]+)\s+device\s*$') { $Matches[1] }
    })
    if ($Requested) {
        if ($online -cnotcontains $Requested) { throw 'Requested emulator is not online. Check adb devices.' }
        return $Requested
    }
    if (!$online.Count) { throw 'Start an Android emulator and wait for it to finish booting.' }
    if ($online.Count -gt 1) { throw "Choose one with -Serial. Online emulators: $($online -join ', ')" }
    return $online[0]
}

function Wait-LocationResult($Operation, [type]$ResultType) {
    $method = [System.WindowsRuntimeSystemExtensions].GetMethods() |
        Where-Object { $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and
            $_.GetParameters().Count -eq 1 -and
            $_.GetParameters()[0].ParameterType.Name -like 'IAsyncOperation?1' } |
        Select-Object -First 1
    $task = $method.MakeGenericMethod($ResultType).Invoke($null, @($Operation))
    if (!$task.Wait(35000)) { throw 'Windows location timed out. Check location services and try again.' }
    return $task.Result
}

function Get-WindowsFix {
    $access = Wait-LocationResult ([Windows.Devices.Geolocation.Geolocator]::RequestAccessAsync()) ([Windows.Devices.Geolocation.GeolocationAccessStatus])
    if ($access.ToString() -ne 'Allowed') {
        throw 'Allow location services and desktop app location access in Windows Settings > Privacy & security > Location.'
    }
    $locator = [Windows.Devices.Geolocation.Geolocator]::new()
    $locator.DesiredAccuracy = [Windows.Devices.Geolocation.PositionAccuracy]::High
    $operation = $locator.GetGeopositionAsync([TimeSpan]::FromSeconds(5), [TimeSpan]::FromSeconds(25))
    $fix = Wait-LocationResult $operation ([Windows.Devices.Geolocation.Geoposition])
    return $fix.Coordinate
}

function Format-EmulatorFix($Coordinate) {
    $age = ([DateTimeOffset]::UtcNow - $Coordinate.Timestamp).TotalSeconds
    if ($age -gt 35 -or $age -lt -5 -or $Coordinate.PositionSource.ToString() -eq 'Default') {
        throw 'Windows returned a stale or default location. Try again.'
    }
    $point = $Coordinate.Point.Position
    $lon = $point.Longitude
    $lat = $point.Latitude
    if ($null -eq $lon -or $null -eq $lat -or
        !($lon -ge -180 -and $lon -le 180 -and $lat -ge -90 -and $lat -le 90) -or
        ($lon -eq 0 -and $lat -eq 0)) { throw 'Invalid Windows location.' }
    # The emulator console requires longitude first and decimal points in every locale.
    $format = [Globalization.CultureInfo]::InvariantCulture
    $lon.ToString('F6', $format)
    $lat.ToString('F6', $format)
}

function Invoke-GpsSync {
    $adb = Find-Adb
    $devices = & $adb devices
    if ($LASTEXITCODE -ne 0) { throw 'adb devices failed. Check Android SDK Platform-Tools.' }
    $id = Select-Emulator $devices $Serial
    $boot = & $adb -s $id shell getprop sys.boot_completed
    if ($LASTEXITCODE -ne 0 -or $boot -notcontains '1') { throw 'Wait for Android to finish booting.' }
    $enabled = & $adb -s $id shell cmd location is-location-enabled
    if ($LASTEXITCODE -ne 0 -or $enabled -notcontains 'true') {
        throw 'Could not confirm Android Location is on. Enable it on the emulator and retry.'
    }
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Devices.Geolocation.Geolocator,Windows.Devices.Geolocation,ContentType=WindowsRuntime]
    if ($Check) {
        Write-Host "$id is ready. No Windows location requested or sent."
        return
    }
    Write-Host "Sending one Windows location to $id. Emulator apps may see it until you change it."
    $coordinate = Get-WindowsFix
    $pair = @(Format-EmulatorFix $coordinate)
    Write-Host "Estimated Windows accuracy: $([Math]::Ceiling($coordinate.Accuracy)) m"
    if ($coordinate.Accuracy -gt 1000) { Write-Warning 'Very approximate estimate. Verify the pin manually.' }
    $reply = & $adb -s $id emu geo fix $pair[0] $pair[1]
    if ($LASTEXITCODE -ne 0 -or !($reply -match '^OK\s*$')) {
        throw 'Emulator did not confirm the location update.'
    }
    Write-Host 'Location sent. Tap GPS in Report Accident and verify the pin before confirming.'
}

if ($MyInvocation.InvocationName -ne '.') {
    $ErrorActionPreference = 'Stop'
    try { Invoke-GpsSync } catch {
        Write-Host "GPS sync failed: $($_.Exception.Message)" -ForegroundColor Red
        exit 1
    }
}
