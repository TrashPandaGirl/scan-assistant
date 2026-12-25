function Get-ScanNameError {
    param([string]$Name)
    $name = $Name
    if ([string]::IsNullOrWhiteSpace($name)) { return 'Bitte einen Dateinamen eingeben.' }
    if ($name.StartsWith(' ') -or $name.EndsWith(' ') -or $name.EndsWith('.')) {
        return 'Der Name darf nicht mit einem Leerzeichen beginnen oder mit Leerzeichen/Punkt enden.'
    }
    if ($name -match '[<>:"/\\|?*\x00-\x1F]') { return 'Der Name enthält unzulässige Zeichen.' }
    if ($name -match '^(CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³]|CONIN\$|CONOUT\$)([ .]|$)') {
        return 'Dieser Name ist unter Windows reserviert.'
    }
    if ($name.Length -gt 180) { return 'Bitte höchstens 180 Zeichen verwenden.' }
    return $null
}

function Get-ScanTarget {
    param([string]$Source, [string]$InputName)
    $base = $InputName
    if ($base.EndsWith('.pdf', [StringComparison]::OrdinalIgnoreCase)) {
        $base = $base.Substring(0, $base.Length - 4)
    }
    $errorText = Get-ScanNameError $base
    if ($errorText) { throw $errorText }
    $target = [IO.Path]::Combine([IO.Path]::GetDirectoryName($Source), $base + '.pdf')
    if ($target.Length -ge 260) { throw 'Der vollständige Dateipfad ist zu lang.' }
    return $target
}

function Test-ScanReady {
    param([string]$Path)
    $stream = $null
    try {
        # Share everything: a finished PDF that is open in a viewer must still be offered.
        # A scanner that is still writing blocks this or has not written %%EOF yet.
        $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
        if ($stream.Length -lt 12) { return $false }
        $header = New-Object byte[] 5
        if ($stream.Read($header, 0, 5) -ne 5) { return $false }
        if ([Text.Encoding]::ASCII.GetString($header) -ne '%PDF-') { return $false }
        $count = [int][Math]::Min(4096, $stream.Length)
        $tail = New-Object byte[] $count
        $null = $stream.Seek(-$count, [IO.SeekOrigin]::End)
        $read = $stream.Read($tail, 0, $count)
        return [Text.Encoding]::ASCII.GetString($tail, 0, $read).Contains('%%EOF')
    } catch { return $false }
    finally { if ($null -ne $stream) { $stream.Dispose() } }
}

function Test-ScanIdle {
    # Not a clean PDF, but nobody is using the file any more.
    param([string]$Path)
    $stream = $null
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
        return ($stream.Length -gt 0)
    } catch { return $false }
    finally { if ($null -ne $stream) { $stream.Dispose() } }
}

function Move-ScanSafely {
    param([string]$Source, [string]$Target)
    if ([string]::Equals($Source, $Target, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    if ([IO.File]::Exists($Target) -or [IO.Directory]::Exists($Target)) {
        throw 'Dieser Dateiname ist bereits vergeben. Bitte einen anderen Namen wählen.'
    }
    # File.Move on .NET Framework never overwrites an existing destination.
    [IO.File]::Move($Source, $Target)
    return $true
}


# --- Queue: which files are known, which are waiting. No user interface here. ---

$ScanStableSeconds = 3
$ScanIdleSeconds = 30

function New-PathSet {
    param([string[]]$Paths = @())
    # The comma keeps PowerShell from unrolling the set.
    return ,[Collections.Generic.HashSet[string]]::new([string[]]$Paths, [StringComparer]::OrdinalIgnoreCase)
}

function New-ScanState {
    # Loads the known files. First run ever: everything already in the folder counts as known.
    # Throws if the folder is unreachable; the caller simply tries again.
    param([string]$Folder, [string]$StateFile)
    $header = "scan-assistant-1|$Folder"
    $state = @{ Folder = $Folder; StateFile = $StateFile; Header = $header
                Seen = $null; Pending = @{}; LastPoll = $null; Dirty = $false; Resumed = $false }
    if ([IO.File]::Exists($StateFile)) {
        $lines = [IO.File]::ReadAllLines($StateFile)
        if ($lines.Length -ge 1 -and $lines[0] -eq $header) {
            $state.Seen = New-PathSet @($lines | Select-Object -Skip 1)
            $state.Resumed = $true
        }
    }
    if (-not $state.Resumed) {
        $state.Seen = New-PathSet ([IO.Directory]::GetFiles($Folder, '*.pdf'))
        $state.Dirty = $true
        Save-ScanState $state
    }
    return $state
}

function Save-ScanState {
    # A failed save must never stop the popups; Dirty stays set and the next poll retries.
    param($State)
    try {
        $temp = $State.StateFile + '.tmp'
        [IO.File]::WriteAllLines($temp, [string[]](@($State.Header) + @($State.Seen)))
        if ([IO.File]::Exists($State.StateFile)) {
            [IO.File]::Replace($temp, $State.StateFile, [NullString]::Value)
        } else { [IO.File]::Move($temp, $State.StateFile) }
        $State.Dirty = $false
    } catch { $State.Dirty = $true }
}

function Update-ScanQueue {
    param($State, [DateTime]$Now)
    # Set operations instead of per-file loops: the folder holds thousands of scans.
    $present = New-PathSet ([IO.Directory]::GetFiles($State.Folder, '*.pdf'))
    $before = $State.Seen.Count
    $State.Seen.IntersectWith($present)
    $vanished = $before - $State.Seen.Count
    if ($vanished -gt 0) { $State.Dirty = $true }
    $present.ExceptWith($State.Seen)

    foreach ($key in @($State.Pending.Keys)) {
        if (-not $present.Contains($key)) { $State.Pending.Remove($key) }
    }
    foreach ($path in $present) {
        $file = [IO.FileInfo]::new($path)
        if (-not $file.Exists -or $file.Extension -ine '.pdf') { continue }
        $entry = $State.Pending[$path]
        if (-not $entry -and $vanished -gt 0 -and $State.LastPoll -and
            $file.CreationTimeUtc -lt $State.LastPoll.AddSeconds(-2)) {
            # A known file disappeared and an equally old one appeared: renamed in Explorer, not a new scan.
            $vanished--
            $null = $State.Seen.Add($path)
            continue
        }
        $stamp = "$($file.Length):$($file.LastWriteTimeUtc.Ticks)"
        if (-not $entry) {
            $State.Pending[$path] = @{ Stamp = $stamp; StableSince = $Now; Arrived = $Now
                                       Created = $file.CreationTimeUtc; NotBefore = [DateTime]::MinValue }
        } elseif ($entry.Stamp -ne $stamp) {
            $entry.Stamp = $stamp
            $entry.StableSince = $Now
        }
    }
    $State.LastPoll = $Now
    if ($State.Dirty) { Save-ScanState $State }
}

function Get-NextScan {
    param($State, [DateTime]$Now)
    $ordered = @($State.Pending.GetEnumerator() | Sort-Object -Property @{Expression={$_.Value.Arrived}}, @{Expression={$_.Value.Created}}, Key)
    foreach ($item in $ordered) {
        if ($item.Value.NotBefore -gt $Now) { continue }
        $stable = ($Now - $item.Value.StableSince).TotalSeconds
        if ($stable -lt $ScanStableSeconds) { continue }
        if ((Test-ScanReady $item.Key) -or ($stable -ge $ScanIdleSeconds -and (Test-ScanIdle $item.Key))) { return $item.Key }
    }
    return $null
}

function Complete-Scan {
    param($State, [string[]]$Paths)
    foreach ($path in $Paths) {
        $State.Pending.Remove($path)
        if ([IO.File]::Exists($path)) { $null = $State.Seen.Add($path) } else { $null = $State.Seen.Remove($path) }
    }
    Save-ScanState $State
}

function Suspend-Scan {
    param($State, [string]$Path, [DateTime]$Until)
    if ($State.Pending.ContainsKey($Path)) { $State.Pending[$Path].NotBefore = $Until }
}

function Resume-AllScans {
    param($State)
    foreach ($entry in $State.Pending.Values) { $entry.NotBefore = [DateTime]::MinValue }
}
