. (Join-Path $PSScriptRoot 'SetupCommon.ps1')
try {
    if (Test-Path -LiteralPath $ShortcutPath) {
        $shell = New-Object -ComObject WScript.Shell
        $link = $shell.CreateShortcut($ShortcutPath)
        if ($link.Arguments -notlike ('*' + (Join-Path $InstallDir 'Start.js') + '*')) {
            throw 'Eine gleichnamige Autostart-Verknüpfung gehört nicht zu diesem Programm. Bitte manuell prüfen.'
        }
        Remove-Item -LiteralPath $ShortcutPath -Force
    }
    Stop-InstalledAssistant
    if (Test-Path -LiteralPath $InstallDir) {
        if ([string]::Equals($PSScriptRoot.TrimEnd('\'), $InstallDir.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)) {
            # Running from installed folder: move the process working directory elsewhere first.
            Set-Location -LiteralPath $env:LOCALAPPDATA
            [Environment]::CurrentDirectory = $env:LOCALAPPDATA
        }
        Remove-Item -LiteralPath $InstallDir -Recurse -Force
    }
    Write-Host 'Scan Assistant wurde entfernt. Der Scanordner und alle PDFs bleiben unverändert.' -ForegroundColor Green
    exit 0
} catch {
    Write-Host ('Fehler: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
