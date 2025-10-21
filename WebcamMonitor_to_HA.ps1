# WebcamMonitor.ps1
# Detects webcam use and triggers a Home Assistant webhook on state change.
# Works with Windows 10/11 and PowerShell 5.1+.
# ---------------------------------------------------------------------------
 
# --- CONFIG ---
$WebhookOn  = 'https://YourHomeAssistant:8123/api/webhook/YourWebhookID'
$WebhookOff = 'https://YourHomeAssistant:8123/api/webhook/YourWebhookID'
$IntervalSeconds = 3
$LogPath = 'C:\ProgramData\WebcamMonitor\monitor.log'
# ---------------------------------------------------------------------------
 
# Ensure log directory exists
New-Item -Path (Split-Path $LogPath) -ItemType Directory -Force | Out-Null
 
function Write-Log($msg) {
    $ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "$ts $msg" | Out-File -FilePath $LogPath -Append -Encoding utf8
}
 
# Registry roots for webcam detection
$capRoots = @(
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\webcam',
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\camera'
)
 
# --- Function: Check if webcam currently in use ---
function Test-WebcamInUse {
    foreach ($root in $capRoots) {
        if (-not (Test-Path $root)) { continue }
        foreach ($sub in Get-ChildItem -Path $root -Recurse -ErrorAction SilentlyContinue) {
            $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
            if ($props.PSObject.Properties.Name -contains 'LastUsedTimeStop') {
                if (($props.LastUsedTimeStop -is [int64]) -and ($props.LastUsedTimeStop -eq 0)) {
                    return $true
                }
            }
        }
    }
    return $false
}
 
# --- Function: Fire appropriate Home Assistant webhook ---
function Send-WebcamState([bool]$state) {
    $uri = if ($state) { $WebhookOn } else { $WebhookOff }
    try {
        Invoke-RestMethod -Method Post -Uri $uri -TimeoutSec 5 | Out-Null
        Write-Log "Webhook sent: $($uri.Split('/')[-1]) (state=$state)"
    }
    catch {
        Write-Log "Webhook failed ($state): $($_.Exception.Message)"
    }
}
 
# --- MAIN LOOP ---
Write-Log "----- Webcam monitor started (interval=${IntervalSeconds}s) -----"
$previousState = $null
 
while ($true) {
    try {
        $currentState = Test-WebcamInUse
        if ($currentState -ne $previousState) {
            Write-Log "State change detected: WebcamInUse=$currentState"
            Send-WebcamState -state $currentState
            $previousState = $currentState
        }
    }
    catch {
        Write-Log "Error in loop: $($_.Exception.Message)"
    }
    Start-Sleep -Seconds $IntervalSeconds
}
