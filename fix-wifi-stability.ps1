<#
.SYNOPSIS
    Fixes Windows 10/11 USB Wi-Fi auto-scanning & disconnection issues (especially Realtek 8821CU).

.DESCRIPTION
    Addresses the four common Windows causes of Wi-Fi failing to auto-scan/auto-connect or dropping:
      1. Sets WcmSvc policy fMinimizeConnections = 0 so Windows allows simultaneous Ethernet + Wi-Fi.
      2. Disables Windows device power-off (PnPCapabilities = 24) and clears driver sleep/USB suspend
         flags (EnableUsbSS = 0, bFwCtrlLPS = 0, SoftwareRadioOff = 0, RFOff = 0) on the Wi-Fi adapter.
      3. Disables USB Selective Suspend on AC and DC in the active Windows Power Plan.
      4. Ensures WlanSvc & WcmSvc are Running and restarts the Wi-Fi adapter so changes apply immediately.

    Saves a backup to %AppData%\DualWanBalancer\wifi-stability-backup.json so -Revert restores defaults.

.NOTES
    Author: Omkar Waghmare
    License: MIT

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\fix-wifi-stability.ps1
    powershell -ExecutionPolicy Bypass -File .\fix-wifi-stability.ps1 -Revert
#>
[CmdletBinding()]
param(
    [string]$WifiAlias,
    [switch]$Revert,
    [switch]$OpenLocationSettings
)

$ErrorActionPreference = 'Stop'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "Please run PowerShell as Administrator to modify Wi-Fi driver power & policy settings."
    exit 1
}

$backupDir = Join-Path $env:APPDATA 'DualWanBalancer'
if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
$backupPath = Join-Path $backupDir 'wifi-stability-backup.json'
$wcmPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WcmSvc\GroupPolicy'
$classBase = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$usbSubGroup = '2a737441-1930-4402-8d77-b2bebba308a3'
$usbSuspendSetting = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'

function Find-WifiAdapter {
    param([string]$PreferredAlias)
    $all = Get-NetAdapter -ErrorAction Stop | Where-Object {
        $_.HardwareInterface -eq $true -and
        $_.InterfaceDescription -notmatch 'Virtual|Bluetooth|Hyper-V|VMware|VirtualBox|Tunnel|TAP|WireGuard|ZeroTier|Tailscale'
    }
    if ($PreferredAlias) {
        return $all | Where-Object { $_.Name -eq $PreferredAlias } | Select-Object -First 1
    }
    return $all | Where-Object {
        $_.PhysicalMediaType -match '802\.11|Wireless|Native 802\.11' -or
        $_.Name -match 'Wi-Fi|WLAN|Wireless' -or
        $_.InterfaceDescription -match 'Wireless|Wi-Fi|802\.11|WLAN'
    } | Select-Object -First 1
}

function Find-DriverRegPath {
    param([string]$InstanceGuid)
    $subkeys = Get-ChildItem -Path $classBase -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' }
    foreach ($sk in $subkeys) {
        $props = Get-ItemProperty -Path $sk.PSPath -ErrorAction SilentlyContinue
        if ($props.NetCfgInstanceId -eq $InstanceGuid) {
            return $sk.PSPath
        }
    }
    return $null
}

$wifi = Find-WifiAdapter -PreferredAlias $WifiAlias
if (-not $wifi) {
    Write-Error "No physical Wi-Fi adapter found."
    exit 1
}

$driverRegPath = Find-DriverRegPath -InstanceGuid $wifi.InterfaceGuid
Write-Host "Target Wi-Fi Adapter : $($wifi.Name) ($($wifi.InterfaceDescription))" -ForegroundColor Cyan
Write-Host "Driver Version       : $($wifi.DriverVersion) ($($wifi.DriverDate))" -ForegroundColor Cyan
if ($driverRegPath) {
    Write-Host "Driver Registry Key  : $driverRegPath" -ForegroundColor DarkGray
}

if ($Revert) {
    if (Test-Path $backupPath) {
        $b = Get-Content -Path $backupPath -Raw | ConvertFrom-Json
        if ($b.HadWcmMinimize -and $null -ne $b.WcmMinimizeValue) {
            if (-not (Test-Path $wcmPolicyPath)) { New-Item -Path $wcmPolicyPath -Force | Out-Null }
            Set-ItemProperty -Path $wcmPolicyPath -Name 'fMinimizeConnections' -Value ([int]$b.WcmMinimizeValue) -Type DWord
        } else {
            Remove-ItemProperty -Path $wcmPolicyPath -Name 'fMinimizeConnections' -ErrorAction SilentlyContinue
        }

        if ($driverRegPath -and $b.DriverProps) {
            foreach ($propName in @('PnPCapabilities', 'EnableUsbSS', 'bFwCtrlLPS')) {
                $val = $b.DriverProps.$propName
                if ($null -ne $val) {
                    Set-ItemProperty -Path $driverRegPath -Name $propName -Value ([int]$val) -Type DWord
                }
            }
        }

        powercfg /setacvalueindex SCHEME_CURRENT $usbSubGroup $usbSuspendSetting 1 | Out-Null
        powercfg /setdcvalueindex SCHEME_CURRENT $usbSubGroup $usbSuspendSetting 1 | Out-Null
        powercfg /setactive SCHEME_CURRENT | Out-Null
        Remove-Item -Path $backupPath -Force -ErrorAction SilentlyContinue
    } else {
        Remove-ItemProperty -Path $wcmPolicyPath -Name 'fMinimizeConnections' -ErrorAction SilentlyContinue
        if ($driverRegPath) {
            Set-ItemProperty -Path $driverRegPath -Name 'PnPCapabilities' -Value 16 -Type DWord -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $driverRegPath -Name 'EnableUsbSS' -Value 1 -Type DWord -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $driverRegPath -Name 'bFwCtrlLPS' -Value 1 -Type DWord -ErrorAction SilentlyContinue
        }
        powercfg /setacvalueindex SCHEME_CURRENT $usbSubGroup $usbSuspendSetting 1 | Out-Null
        powercfg /setdcvalueindex SCHEME_CURRENT $usbSubGroup $usbSuspendSetting 1 | Out-Null
        powercfg /setactive SCHEME_CURRENT | Out-Null
    }

    Restart-NetAdapter -Name $wifi.Name -ErrorAction SilentlyContinue
    Write-Host "Reverted Wi-Fi power & connection policy settings." -ForegroundColor Green
    exit 0
}

# Save backup once before applying changes
if (-not (Test-Path $backupPath)) {
    $wcmExisting = Get-ItemProperty -Path $wcmPolicyPath -ErrorAction SilentlyContinue
    $hadWcm = $null -ne $wcmExisting -and $null -ne $wcmExisting.fMinimizeConnections
    $drv = if ($driverRegPath) { Get-ItemProperty -Path $driverRegPath -ErrorAction SilentlyContinue } else { $null }
    $backup = @{
        Timestamp        = (Get-Date).ToString('o')
        AdapterName      = $wifi.Name
        HadWcmMinimize   = $hadWcm
        WcmMinimizeValue = if ($hadWcm) { [int]$wcmExisting.fMinimizeConnections } else { $null }
        DriverProps      = @{
            PnPCapabilities = if ($drv -and $null -ne $drv.PnPCapabilities) { [int]$drv.PnPCapabilities } else { $null }
            EnableUsbSS     = if ($drv -and $null -ne $drv.EnableUsbSS) { [int]$drv.EnableUsbSS } else { $null }
            bFwCtrlLPS      = if ($drv -and $null -ne $drv.bFwCtrlLPS) { [int]$drv.bFwCtrlLPS } else { $null }
        }
    }
    $backup | ConvertTo-Json -Depth 4 | Set-Content -Path $backupPath -Encoding UTF8
}

# 1. Allow simultaneous Ethernet + Wi-Fi auto-connect/scanning
if (-not (Test-Path $wcmPolicyPath)) { New-Item -Path $wcmPolicyPath -Force | Out-Null }
Set-ItemProperty -Path $wcmPolicyPath -Name 'fMinimizeConnections' -Value 0 -Type DWord
Write-Host "[OK] Set WcmSvc fMinimizeConnections = 0 (allow simultaneous Ethernet + Wi-Fi)." -ForegroundColor Green

# 2. Disable Windows & Realtek driver power-saving / USB selective suspend
if ($driverRegPath) {
    $cur = Get-ItemProperty -Path $driverRegPath -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $driverRegPath -Name 'PnPCapabilities' -Value 24 -Type DWord
    if ($null -ne $cur.EnableUsbSS -or $wifi.InterfaceDescription -match 'USB|Realtek|8821') {
        Set-ItemProperty -Path $driverRegPath -Name 'EnableUsbSS' -Value 0 -Type DWord
    }
    if ($null -ne $cur.bFwCtrlLPS -or $wifi.InterfaceDescription -match 'Realtek|8821') {
        Set-ItemProperty -Path $driverRegPath -Name 'bFwCtrlLPS' -Value 0 -Type DWord
    }
    if ($null -ne $cur.SoftwareRadioOff) {
        Set-ItemProperty -Path $driverRegPath -Name 'SoftwareRadioOff' -Value 0 -Type DWord
    }
    if ($null -ne $cur.RFOff) {
        Set-ItemProperty -Path $driverRegPath -Name 'RFOff' -Value 0 -Type DWord
    }
    Write-Host "[OK] Disabled PnPCapabilities power-off (24), EnableUsbSS (0), and bFwCtrlLPS (0)." -ForegroundColor Green
}

# 3. Disable USB Selective Suspend in active Windows Power Plan (AC + DC)
powercfg /setacvalueindex SCHEME_CURRENT $usbSubGroup $usbSuspendSetting 0 | Out-Null
powercfg /setdcvalueindex SCHEME_CURRENT $usbSubGroup $usbSuspendSetting 0 | Out-Null
powercfg /setactive SCHEME_CURRENT | Out-Null
Write-Host "[OK] Disabled USB Selective Suspend on AC & DC in current power plan." -ForegroundColor Green

# 4. Ensure WLAN & Connection Manager services are automatic and running, then restart Wi-Fi adapter
foreach ($svcName in @('WlanSvc', 'WcmSvc')) {
    Set-Service -Name $svcName -StartupType Automatic -ErrorAction SilentlyContinue
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -ne 'Running') {
        Start-Service -Name $svcName -ErrorAction SilentlyContinue
    }
}
Restart-NetAdapter -Name $wifi.Name -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
Write-Host "[OK] Restarted '$($wifi.Name)' adapter so updated power settings take effect immediately." -ForegroundColor Green

# 5. Check Windows 11 Location Services permission (required on Win 11 24H2 for some WLAN scan APIs)
$loc = Get-ItemProperty -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' -ErrorAction SilentlyContinue
if ($loc -and $loc.Value -eq 'Deny') {
    Write-Host "[Note] Windows Location permission is currently 'Deny'. On Windows 11 24H2, enabling Location Services helps apps & netsh scan Wi-Fi SSIDs." -ForegroundColor Yellow
    if ($OpenLocationSettings) {
        Start-Process 'ms-settings:privacy-location'
    }
}
