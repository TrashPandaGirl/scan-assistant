. (Join-Path $PSScriptRoot 'SetupCommon.ps1')
# Only checks and, if needed, starts the background program. This window can be closed at any time.
function Show-Check([bool]$Ok, [string]$Good, [string]$Bad) {
    if ($Ok) { Write-Host "OK      $Good" -ForegroundColor Green } else { Write-Host "PROBLEM $Bad" -ForegroundColor Red }
}
try {
    Write-Host 'Dieses Fenster prüft nur. Der Scan Assistant läuft unabhängig davon im Hintergrund.'
    Write-Host ''
    $installed = Test-Path -LiteralPath (Join-Path $InstallDir 'ScanAssistant.ps1')
    Show-Check $installed 'Programm installiert' 'Nicht installiert. Bitte Installieren.cmd ausführen.'
    if (-not $installed) { exit 1 }

    $folderOk = Test-Path -LiteralPath $ScanFolder
    Show-Check $folderOk "Scanordner erreichbar: $ScanFolder" "Scanordner nicht erreichbar: $ScanFolder"
    Show-Check (Test-Path -LiteralPath $ShortcutPath) 'Autostart eingerichtet' 'Autostart fehlt. Bitte Installieren.cmd erneut ausführen.'

    # Task manager / Settings > Startup apps: an odd first byte means switched off.
    $approved = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' -Name 'Scan Assistant.lnk' -ErrorAction SilentlyContinue
    $disabled = $approved -and ($approved.'Scan Assistant.lnk'[0] % 2 -eq 1)
    Show-Check (-not $disabled) 'Autostart nicht abgeschaltet' 'Autostart ist in Windows abgeschaltet. Task-Manager > Autostart von Apps > Scan Assistant aktivieren.'

    $running = Test-AssistantRunning
    if (-not $running) {
        Write-Host 'Das Hintergrundprogramm läuft nicht und wird jetzt gestartet ...'
        $running = Start-InstalledAssistant
    }
    Show-Check $running 'Hintergrundprogramm läuft' 'Hintergrundprogramm startet nicht. Möglicher Grund: Virenschutz oder Firmenrichtlinie. Siehe Protokoll unten.'

    if ($running -and $folderOk -and (Read-Host 'Testdatei in den Scanordner legen und Fenster prüfen? (J/N)') -eq 'J') {
        $test = Join-Path $ScanFolder ('Scan-Assistant-Test-' + (Get-Date -Format 'HHmmss') + '.pdf')
        [IO.File]::WriteAllText($test, "%PDF-1.4`nTestdatei`n%%EOF`n")
        Write-Host 'In etwa 5 Sekunden muss das Fenster erscheinen. Dort bitte Überspringen drücken.'
        $null = Read-Host 'Danach hier Enter drücken'
        if (Test-Path -LiteralPath $test) { Remove-Item -LiteralPath $test -Force; Write-Host 'Testdatei wieder entfernt.' }
        else { Write-Host 'Die Testdatei wurde umbenannt. Bitte im Scanordner selbst löschen.' }
    }

    $log = Join-Path $InstallDir 'Protokoll.log'
    if (Test-Path -LiteralPath $log) {
        Write-Host ''
        Write-Host 'Letzte Einträge im Protokoll:'
        Get-Content -LiteralPath $log -Tail 15 -Encoding UTF8
    }
} catch {
    Write-Host ('Fehler: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
