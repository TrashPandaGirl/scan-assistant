. (Join-Path $PSScriptRoot 'SetupCommon.ps1')
try {
    if ([string]::Equals($PSScriptRoot.TrimEnd('\'), $InstallDir.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Bitte die Installation aus dem entpackten ZIP-Ordner starten, nicht aus AppData.'
    }
    $folder = $ScanFolder
    if (-not [IO.Directory]::Exists($folder)) { throw "Scanordner nicht gefunden: $folder" }
    $null = @(Get-ChildItem -LiteralPath $folder -Filter '*.pdf' -File -ErrorAction Stop)
    # Verify create, rename and delete permission without touching any scans.
    $probe = Join-Path $folder ('.scan-assistant-' + [Guid]::NewGuid().ToString('N') + '.tmp')
    $probe2 = $probe + '.renamed'
    try {
        [IO.File]::WriteAllText($probe, 'Berechtigungstest')
        [IO.File]::Move($probe, $probe2)
        [IO.File]::Delete($probe2)
    } catch {
        throw "Keine ausreichenden Schreib-/Änderungsrechte in $folder. Bitte Ordnerberechtigungen für das normale Windows-Konto prüfen."
    } finally {
        foreach ($p in @($probe,$probe2)) {
            if ([IO.File]::Exists($p)) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
        }
    }
    if (-not [IO.File]::Exists($WscriptExe)) { throw 'Windows Script Host fehlt; der unsichtbare Start ist nicht verfügbar.' }
    if (Test-Path -LiteralPath $ShortcutPath) {
        $existingShell = New-Object -ComObject WScript.Shell
        $existingLink = $existingShell.CreateShortcut($ShortcutPath)
        if ($existingLink.Arguments -notlike ('*' + (Join-Path $InstallDir 'Start.js') + '*')) {
            throw 'Eine gleichnamige Autostart-Verknüpfung gehört nicht zu diesem Programm. Bitte manuell prüfen.'
        }
    }
    Stop-InstalledAssistant
    $null = New-Item -Path $InstallDir -ItemType Directory -Force
    foreach ($filename in @('ScanAssistant.ps1','Core.ps1','Start.js','SetupCommon.ps1','Deinstallieren.ps1','Deinstallieren.cmd','README.txt','Diagnose.cmd','Diagnose.ps1','Selbsttest.ps1','Selbsttest.cmd')) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $filename) -Destination (Join-Path $InstallDir $filename) -Force
    }
    Get-ChildItem -LiteralPath $InstallDir -File | Unblock-File
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($ShortcutPath)
    $shortcut.TargetPath = $WscriptExe
    $shortcut.Arguments = '//B //Nologo "' + (Join-Path $InstallDir 'Start.js') + '"'
    $shortcut.WorkingDirectory = $InstallDir
    $shortcut.Description = 'Scan Assistant: Neue PDFs im Firmenordner umbenennen'
    $shortcut.IconLocation = "$PowerShellExe,0"
    $shortcut.Save()
    if (-not (Start-InstalledAssistant)) {
        throw "Dateien und Autostart wurden eingerichtet, aber der Hintergrundstart konnte nicht bestätigt werden. Diagnose.cmd starten und Fehlermeldung prüfen."
    }
    Write-Host ''
    Write-Host 'Installation abgeschlossen. Der Scan Assistant läuft im Hintergrund.' -ForegroundColor Green
    Write-Host 'Das Symbol befindet sich neben der Uhr (ggf. unter dem Pfeil für ausgeblendete Symbole).'
    Write-Host 'Bitte jetzt einen neuen Testscan erstellen.'
    exit 0
} catch {
    Write-Host ('Fehler: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
