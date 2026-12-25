$ErrorActionPreference = 'Stop'
$InstallDir = Join-Path $env:LOCALAPPDATA 'FirmaScanAssistant'
$ScanFolder = 'C:\Firma\xScan'
$StartupDir = [Environment]::GetFolderPath('Startup')
$ShortcutPath = Join-Path $StartupDir 'Scan Assistant.lnk'
$PowerShellExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$WscriptExe = Join-Path $env:SystemRoot 'System32\wscript.exe'
$Sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$MutexName = "Local\FirmaScanAssistant-$Sid"

function Stop-InstalledAssistant {
    if (-not (Test-Path -LiteralPath $InstallDir)) { return }
    $marker = Join-Path $InstallDir 'stop.request'
    [IO.File]::WriteAllText($marker, 'stop')
    $mutex = $null
    $owned = $false
    try {
        try { $mutex = [Threading.Mutex]::OpenExisting($MutexName) }
        catch [Threading.WaitHandleCannotBeOpenedException] { return }
        try { $owned = $mutex.WaitOne(12000) }
        catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { throw 'Scan Assistant konnte nicht beendet werden. Bitte über das Symbol neben der Uhr beenden und erneut versuchen.' }
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        if ($mutex) { $mutex.Dispose() }
        # Never leave the marker behind, it would keep the assistant from starting.
        Remove-Item -LiteralPath $marker -Force -ErrorAction SilentlyContinue
    }
}

function Test-AssistantRunning {
    try {
        [Threading.Mutex]::OpenExisting($MutexName).Dispose()
        return $true
    } catch [Threading.WaitHandleCannotBeOpenedException] { return $false }
}

function Start-InstalledAssistant {
    # Returns $true once the assistant is running.
    Start-Process -FilePath $WscriptExe -ArgumentList ('//B //Nologo "' + (Join-Path $InstallDir 'Start.js') + '"')
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 250
        if (Test-AssistantRunning) { return $true }
    }
    return $false
}
