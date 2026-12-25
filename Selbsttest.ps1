$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Core.ps1')
function Assert([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw "FEHLER: $Message" }
    Write-Host "OK: $Message" -ForegroundColor Green
}
$dir = Join-Path ([IO.Path]::GetTempPath()) ('ScanAssistantTest-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -Path $dir -ItemType Directory
try {
    $source = Join-Path $dir 'Beleg.pdf'
    $target = Join-Path $dir 'Rechnung Müller.pdf'
    [IO.File]::WriteAllText($source, "%PDF-1.4`nTestdaten`n%%EOF`n")
    Assert (Test-ScanReady $source) 'PDF mit Abschlussmarkierung erkannt'
    $lock = [IO.File]::Open($source, [IO.FileMode]::Open, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try { Assert (-not (Test-ScanReady $source)) 'Gesperrte Datei noch nicht bereit' }
    finally { $lock.Dispose() }
    $incomplete = Join-Path $dir 'Unfertig.pdf'
    [IO.File]::WriteAllText($incomplete, '%PDF-1.4 Unfertig')
    Assert (-not (Test-ScanReady $incomplete)) 'Unvollständige PDF noch nicht bereit'
    Assert ((Get-ScanTarget $source 'Rechnung Müller.pdf') -eq $target) 'Dateiendung und Umlaute korrekt'
    foreach ($bad in @('', '../a', 'CON', 'NUL.txt', 'AUX.pdf', 'test:', 'name.','name ', 'a/b', 'COM1')) {
        $rejected = $false
        try { $null = Get-ScanTarget $source $bad } catch { $rejected = $true }
        Assert $rejected "Ungültiger Name abgewiesen: [$bad]"
    }
    [IO.File]::WriteAllText($target, 'Bestehend')
    $rejected = $false
    try { $null = Move-ScanSafely $source $target } catch { $rejected = $true }
    Assert ($rejected -and [IO.File]::Exists($source) -and ([IO.File]::ReadAllText($target) -eq 'Bestehend')) 'Kollision überschreibt nichts'
    [IO.File]::Delete($target)
    Assert (Move-ScanSafely $source $target) 'Erfolgreiche Umbenennung'
    Assert ((-not [IO.File]::Exists($source)) -and [IO.File]::Exists($target)) 'Nur neuer Dateiname vorhanden'
    Assert (-not (Move-ScanSafely $target $target)) 'Identischer Name bleibt unverändert'
    # --- Warteschlange, mit vorgegebener Uhrzeit statt Warten ---
    $scans = Join-Path $dir 'xScan'
    $null = New-Item -Path $scans -ItemType Directory
    $stateFile = Join-Path $dir 'Bekannt.txt'
    $pdf = "%PDF-1.4`nTestdaten`n%%EOF`n"
    function Add-TestScan([string]$Name, [string]$Text = $pdf) {
        $p = Join-Path $scans $Name
        [IO.File]::WriteAllText($p, $Text)
        return $p
    }
    $old = Add-TestScan 'alt.pdf'
    $t = [DateTime]::UtcNow
    $state = New-ScanState $scans $stateFile
    Update-ScanQueue $state $t
    Assert ($state.Pending.Count -eq 0) 'Erster Start: vorhandene Dateien werden ignoriert'

    $a = Add-TestScan 'scan1.pdf'
    Update-ScanQueue $state $t
    Assert ($null -eq (Get-NextScan $state $t)) 'Neuer Scan: erst abwarten'
    $t = $t.AddSeconds(4)
    Assert ((Get-NextScan $state $t) -eq $a) 'Neuer Scan wird angeboten'
    $viewer = [IO.File]::Open($a, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try { Assert ((Get-NextScan $state $t) -eq $a) 'Auch wenn die PDF gerade angesehen wird' } finally { $viewer.Dispose() }

    Suspend-Scan $state $a $t.AddMinutes(5)
    Assert ($null -eq (Get-NextScan $state $t.AddMinutes(4))) 'Mit X geschlossen: zurückgestellt'
    Assert ((Get-NextScan $state $t.AddMinutes(6)) -eq $a) 'Mit X geschlossen: kommt wieder'
    Resume-AllScans $state
    Assert ((Get-NextScan $state $t) -eq $a) 'Zurückgestellte sofort anzeigen'

    # Programm beendet, währenddessen kommt ein weiterer Scan
    $b = Add-TestScan 'scan2.pdf'
    $state = New-ScanState $scans $stateFile
    Update-ScanQueue $state $t
    Assert ($state.Pending.Count -eq 2 -and $state.Pending.ContainsKey($a) -and $state.Pending.ContainsKey($b)) 'Nach Neustart: offene und verpasste Scans werden nachgeholt'

    $renamed = Join-Path $scans 'Rechnung Müller.pdf'
    $null = Move-ScanSafely $a $renamed
    Complete-Scan $state @($renamed)
    Complete-Scan $state @($a)
    Update-ScanQueue $state $t
    Assert ($state.Pending.Count -eq 1 -and $state.Pending.ContainsKey($b)) 'Umbenannte Datei wird nicht erneut angeboten'
    $a = Add-TestScan 'scan1.pdf'
    Update-ScanQueue $state $t
    Assert ($state.Pending.ContainsKey($a)) 'Drucker darf den alten Namen wiederverwenden'
    Complete-Scan $state @($state.Pending.Keys)
    $state = New-ScanState $scans $stateFile
    Update-ScanQueue $state $t
    Assert ($state.Pending.Count -eq 0) 'Alle überspringen gilt auch nach Neustart'

    $t = [DateTime]::UtcNow.AddMinutes(1)
    $state.LastPoll = $t
    [IO.File]::Move($old, (Join-Path $scans 'alt-neu.pdf'))
    Update-ScanQueue $state $t
    Assert ($state.Pending.Count -eq 0) 'Im Explorer umbenannte alte Datei löst kein Fenster aus'

    $c = Add-TestScan 'defekt.pdf' '%PDF-1.4 ohne Ende'
    Update-ScanQueue $state $t
    Assert ($null -eq (Get-NextScan $state $t.AddSeconds(10))) 'PDF ohne Ende: länger warten'
    Assert ((Get-NextScan $state $t.AddSeconds(31)) -eq $c) 'PDF ohne Ende: nach 30 Sekunden trotzdem anbieten'
    Write-Host 'Alle Selbsttests bestanden.' -ForegroundColor Green
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}
