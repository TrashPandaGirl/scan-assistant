param([string]$Folder = 'C:\Firma\xScan')

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot 'Core.ps1')
[Windows.Forms.Application]::EnableVisualStyles()

$RemindMinutes = 5
$ExitQuit = 0      # ended on purpose
$ExitCrash = 1     # Start.js starts the assistant again
$ExitRunning = 3   # another instance is already running

$script:stopFile = Join-Path $PSScriptRoot 'stop.request'
$script:logFile = Join-Path $PSScriptRoot 'Protokoll.log'
$script:stateFile = Join-Path $PSScriptRoot 'Bekannt.txt'
$script:state = $null
$script:lastTickError = ''
$script:dialog = $null
$script:stopping = $false
$script:folderError = $false
$script:busy = $false
$script:mutex = $null
$script:ownsMutex = $false
$script:tray = $null
$script:timer = $null
$script:context = $null

function Write-ScanLog([string]$Message) {
    try {
        if ((Test-Path -LiteralPath $script:logFile) -and (Get-Item -LiteralPath $script:logFile).Length -gt 1048576) {
            Remove-Item -LiteralPath $script:logFile -Force
        }
        Add-Content -LiteralPath $script:logFile -Value ("{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date), $Message) -Encoding UTF8
    } catch {}
}
function Show-Notice([string]$Message) {
    if ($script:tray) {
        $script:tray.ShowBalloonTip(5000, 'Scan Assistant', $Message, [Windows.Forms.ToolTipIcon]::Info)
    }
}
function Close-Assistant {
    $script:stopping = $true
    if ($script:timer) { $script:timer.Stop() }
    if ($script:dialog -and -not $script:dialog.IsDisposed) { $script:dialog.Close() }
    if ($script:context) { $script:context.ExitThread() }
}

function Use-HiddenStart {
    # Start.js launches PowerShell hidden. Windows applies that "hidden" to the first window the
    # process shows, no matter what the program asks for. This throwaway window takes the hit,
    # otherwise the first popup would be open but invisible and block all following scans.
    $f = New-Object Windows.Forms.Form
    $f.FormBorderStyle = 'FixedDialog'
    $f.ShowInTaskbar = $false
    $f.StartPosition = 'Manual'
    $f.Location = [Drawing.Point]::new(-32000, -32000)
    $f.Show()
    $f.Dispose()
}

function Show-ScanDialog([string]$Path) {
    $form = New-Object Windows.Forms.Form
    $script:dialog = $form
    $form.Text = 'Scan Assistant – Neues Dokument'
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ShowInTaskbar = $true
    $form.TopMost = $true
    $form.AutoScaleMode = 'Dpi'
    $form.ClientSize = [Drawing.Size]::new(540, 330)
    $form.Font = [Drawing.Font]::new('Segoe UI', 10)
    $form.BackColor = [Drawing.Color]::White

    $title = New-Object Windows.Forms.Label
    $title.Text = 'Neuer Scan eingegangen'
    $title.Font = [Drawing.Font]::new('Segoe UI Semibold', 17)
    $title.SetBounds(24, 20, 492, 36)
    $form.Controls.Add($title)

    $original = New-Object Windows.Forms.Label
    $original.Text = "Original: " + [IO.Path]::GetFileName($Path)
    $original.AutoEllipsis = $true
    $original.SetBounds(24, 63, 492, 26)
    $form.Controls.Add($original)

    $preview = New-Object Windows.Forms.Button
    $preview.Text = 'PDF öffnen'
    $preview.SetBounds(24, 99, 150, 36)
    $form.Controls.Add($preview)

    $label = New-Object Windows.Forms.Label
    $label.Text = 'Neuer Dateiname (ohne .pdf)'
    $label.SetBounds(24, 151, 492, 24)
    $form.Controls.Add($label)

    $nameBox = New-Object Windows.Forms.TextBox
    $nameBox.SetBounds(24, 178, 492, 31)
    $nameBox.MaxLength = 184
    $form.Controls.Add($nameBox)

    $hint = New-Object Windows.Forms.Label
    $hint.Text = "Überspringen behält den Originalnamen.`nMit X schließen: Erinnerung in $RemindMinutes Minuten."
    $hint.ForeColor = [Drawing.Color]::DimGray
    $hint.SetBounds(24, 218, 492, 46)
    $form.Controls.Add($hint)

    $skip = New-Object Windows.Forms.Button
    $skip.Text = 'Überspringen'
    $skip.SetBounds(230, 276, 138, 38)
    $form.Controls.Add($skip)

    $skipAll = New-Object Windows.Forms.Button
    $skipAll.SetBounds(24, 276, 196, 38)
    $skipAll.Visible = $false
    $form.Controls.Add($skipAll)

    $rename = New-Object Windows.Forms.Button
    $rename.Text = 'Umbenennen'
    $rename.SetBounds(378, 276, 138, 38)
    $rename.FlatStyle = 'Flat'
    $rename.BackColor = [Drawing.Color]::FromArgb(0, 92, 175)
    $rename.ForeColor = [Drawing.Color]::White
    $form.Controls.Add($rename)

    $form.AcceptButton = $rename

    # Store control references on the form; callbacks execute after this function returns.
    $form.Tag = @{ Path = $Path; Input = $nameBox; Hint = $hint; SkipAll = $skipAll; Result = 'later' }
    $form.Add_Shown({ param($sender, $eventArgs) $sender.Activate(); $sender.Tag.Input.Focus() })
    $preview.Add_Click({
        param($sender, $eventArgs)
        $f = $sender.FindForm()
        try {
            $psi = New-Object Diagnostics.ProcessStartInfo
            $psi.FileName = $f.Tag.Path
            $psi.UseShellExecute = $true
            $null = [Diagnostics.Process]::Start($psi)
            # Stay on top, but out of the way: read the PDF and type the name side by side.
            $area = [Windows.Forms.Screen]::FromControl($f).WorkingArea
            $f.Location = [Drawing.Point]::new($area.Right - $f.Width - 16, $area.Bottom - $f.Height - 16)
            $f.Tag.Input.Focus()
        } catch {
            $f.Tag.Hint.Text = 'PDF konnte nicht geöffnet werden. Prüfe das Standard-PDF-Programm.'
            $f.Tag.Hint.ForeColor = [Drawing.Color]::Firebrick
        }
    })
    $skip.Add_Click({ param($sender, $eventArgs) $f = $sender.FindForm(); $f.Tag.Result = 'done'; $f.Close() })
    $skipAll.Add_Click({ param($sender, $eventArgs) $f = $sender.FindForm(); $f.Tag.Result = 'all'; $f.Close() })
    $rename.Add_Click({
        param($sender, $eventArgs)
        $f = $sender.FindForm()
        $source = [string]$f.Tag.Path
        try {
            $target = Get-ScanTarget -Source $source -InputName $f.Tag.Input.Text
            if (-not [IO.File]::Exists($source)) { throw 'Die Originaldatei wurde verschoben oder gelöscht.' }
            try { $moved = Move-ScanSafely -Source $source -Target $target }
            catch [IO.IOException], [UnauthorizedAccessException] {
                throw 'Umbenennen nicht möglich: Datei ist noch geöffnet oder gesperrt. Bitte PDF schließen und erneut versuchen.'
            }
            # Mark the new name as known immediately, before the next poll.
            if ($moved) { Complete-Scan $script:state @($target) }
            $f.Tag.Result = 'done'
            $f.Close()
        } catch {
            $f.Tag.Hint.Text = $_.Exception.Message
            $f.Tag.Hint.ForeColor = [Drawing.Color]::Firebrick
            $f.Tag.Input.Focus()
        }
    })
    $form.Add_FormClosed({
        param($sender, $eventArgs)
        $script:dialog = $null
        # Quit, logoff or shutdown decide nothing: the scan is offered again after the next start.
        if ($script:stopping) { return }
        $source = [string]$sender.Tag.Path
        switch ($sender.Tag.Result) {
            'done'  { Complete-Scan $script:state @($source) }
            'all'   { Complete-Scan $script:state @($script:state.Pending.Keys) }
            default { Suspend-Scan $script:state $source ([DateTime]::UtcNow.AddMinutes($RemindMinutes)) }
        }
    })
    $form.Show()
    Confirm-DialogVisible
    Write-ScanLog "Fenster angezeigt (sichtbar: $($form.Visible))."
}

function Confirm-DialogVisible {
    if ($script:dialog -and -not $script:dialog.Visible) {
        Write-ScanLog 'Fenster war unsichtbar und wird erneut angezeigt.'
        $script:dialog.Show()
        $script:dialog.Activate()
    }
}

function Update-Dialog {
    $form = $script:dialog
    if (-not $form) { return }
    if ($form.IsDisposed) { $script:dialog = $null; return }
    if (-not [IO.File]::Exists($form.Tag.Path)) { $form.Close(); return }
    Confirm-DialogVisible
    $count = $script:state.Pending.Count
    $form.Tag.SkipAll.Visible = ($count -gt 1)
    $form.Tag.SkipAll.Text = "Alle $count überspringen"
}

function Check-Scans {
    if ($script:busy -or $script:stopping) { return }
    $script:busy = $true
    try {
        if (Test-Path -LiteralPath $script:stopFile) { Close-Assistant; return }
        $now = [DateTime]::UtcNow
        try {
            if (-not $script:state) {
                $script:state = New-ScanState -Folder $Folder -StateFile $script:stateFile
                Write-ScanLog "Überwachung aktiv: $Folder (bekannte Dateien: $($script:state.Seen.Count))"
            }
            Update-ScanQueue $script:state $now
            $script:folderError = $false
        } catch {
            if (-not $script:folderError) {
                $script:folderError = $true
                Write-ScanLog ('Scanordner nicht erreichbar oder keine Leseberechtigung: ' + $_.Exception.Message)
                Show-Notice 'Scanordner nicht erreichbar. Er wird automatisch erneut geprüft.'
            }
            return
        }
        Update-Dialog
        if ($script:dialog) { return }
        $next = Get-NextScan $script:state $now
        if ($next) {
            try { Show-ScanDialog $next; Update-Dialog }
            catch {
                # A half-built window must not block the queue.
                if ($script:dialog) { $script:dialog.Dispose(); $script:dialog = $null }
                throw
            }
        }
        $script:lastTickError = ''
    } catch {
        $message = $_.Exception.Message
        if ($message -ne $script:lastTickError) { Write-ScanLog "Fehler: $message" }
        $script:lastTickError = $message
    }
    finally { $script:busy = $false }
}

$exitCode = $ExitCrash
try {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $script:mutex = [Threading.Mutex]::new($false, "Local\FirmaScanAssistant-$sid")
    try { $script:ownsMutex = $script:mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $script:ownsMutex = $true }
    if (-not $script:ownsMutex) { exit $ExitRunning }
    if (Test-Path -LiteralPath $script:stopFile) {
        # Setup is stopping us right now. An old marker is left over from an aborted setup: ignore it.
        if (((Get-Date) - (Get-Item -LiteralPath $script:stopFile).LastWriteTime).TotalSeconds -lt 60) { exit $ExitQuit }
        Remove-Item -LiteralPath $script:stopFile -Force
    }

    # Errors in button or timer code are logged; they must not end the program.
    [Windows.Forms.Application]::SetUnhandledExceptionMode([Windows.Forms.UnhandledExceptionMode]::CatchException)
    [Windows.Forms.Application]::add_ThreadException({ param($sender, $eventArgs) Write-ScanLog ('Fehler: ' + $eventArgs.Exception.Message) })
    Use-HiddenStart
    $script:context = New-Object Windows.Forms.ApplicationContext
    $script:tray = New-Object Windows.Forms.NotifyIcon
    $script:tray.Icon = [Drawing.SystemIcons]::Information
    $script:tray.Text = 'Scan Assistant – aktiv'
    $menu = New-Object Windows.Forms.ContextMenuStrip
    $openItem = $menu.Items.Add('Scanordner öffnen')
    $openItem.Add_Click({
        try { Start-Process explorer.exe -ArgumentList ('"' + $Folder + '"') } catch { Show-Notice 'Scanordner kann nicht geöffnet werden.' }
    })
    $resumeItem = $menu.Items.Add('Zurückgestellte Scans jetzt anzeigen')
    $resumeItem.Add_Click({ if ($script:state) { Resume-AllScans $script:state; Check-Scans } })
    $quitItem = $menu.Items.Add('Beenden (bis zur nächsten Anmeldung)')
    $quitItem.Add_Click({
        $answer = [Windows.Forms.MessageBox]::Show(
            "Scan Assistant wirklich beenden?`n`nBis zur nächsten Anmeldung erscheint dann kein Fenster mehr für neue Scans.",
            'Scan Assistant', 'YesNo', 'Warning', 'Button2')
        if ($answer -eq 'Yes') { Write-ScanLog 'Vom Benutzer beendet.'; Close-Assistant }
    })
    $script:tray.ContextMenuStrip = $menu
    $script:tray.Visible = $true
    $script:tray.Add_DoubleClick({
        try { Start-Process explorer.exe -ArgumentList ('"' + $Folder + '"') } catch {}
    })
    $script:timer = New-Object Windows.Forms.Timer
    $script:timer.Interval = 900
    $script:timer.Add_Tick({ Check-Scans })
    Check-Scans
    if (-not $script:stopping) {
        $script:timer.Start()
        [Windows.Forms.Application]::Run($script:context)
    }
    if ($script:stopping) { $exitCode = $ExitQuit }
} catch {
    # No message box: it would block the automatic restart until someone clicks it.
    Write-ScanLog ('Unerwartet beendet: ' + $_.Exception.Message)
} finally {
    if ($script:timer) { $script:timer.Stop(); $script:timer.Dispose() }
    if ($script:tray) { $script:tray.Visible = $false; $script:tray.Dispose() }
    if ($script:context) { $script:context.Dispose() }
    if ($script:ownsMutex) { $script:mutex.ReleaseMutex() }
    if ($script:mutex) { $script:mutex.Dispose() }
}
exit $exitCode
