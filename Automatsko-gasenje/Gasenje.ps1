# Windows PowerShell 5.1. Bez parametara radi samo proba.
[CmdletBinding(DefaultParameterSetName = 'Proba')]
param(
    [Parameter(ParameterSetName = 'Proba')][switch] $Proba,
    [Parameter(ParameterSetName = 'Rad')][switch] $Ukljuci
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function Initialize-Desktop {
    Add-Type -ReferencedAssemblies System.dll,System.Drawing.dll -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;

public static class DesktopActivity {
    [StructLayout(LayoutKind.Sequential)]
    private struct LastInput { public uint Size, Time; }
    [StructLayout(LayoutKind.Sequential)]
    private struct Point { public int X, Y; }

    [DllImport("user32.dll")]
    private static extern bool GetLastInputInfo(ref LastInput info);
    [DllImport("user32.dll")]
    private static extern bool GetCursorPos(out Point point);
    [DllImport("kernel32.dll")]
    private static extern uint WTSGetActiveConsoleSessionId();

    private static readonly int session = Process.GetCurrentProcess().SessionId;

    // Dodatno proveri pokazivač kada daljinski alat direktno pomera kursor.
    // Na zaključanom ekranu pozicija može biti nedostupna.
    public static string Read() {
        LastInput input = new LastInput { Size = (uint)Marshal.SizeOf(typeof(LastInput)) };
        if (WTSGetActiveConsoleSessionId() != session || !GetLastInputInfo(ref input))
            return null;
        Point p;
        return input.Time.ToString() + (GetCursorPos(out p) ? "/" + p.X + "/" + p.Y : "");
    }
}

public static class PowerIcon {
    [DllImport("user32.dll")]
    private static extern bool DestroyIcon(IntPtr icon);

    public static Icon Create(string color, bool paused) {
        using (Bitmap image = new Bitmap(32, 32))
        using (Graphics g = Graphics.FromImage(image))
        using (Brush fill = new SolidBrush(ColorTranslator.FromHtml(color)))
        using (Pen stroke = new Pen(Color.White, 3.5f)) {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.FillEllipse(fill, 0, 0, 31, 31);
            stroke.StartCap = stroke.EndCap = LineCap.Round;
            if (paused) {
                g.DrawLine(stroke, 12, 9, 12, 22);
                g.DrawLine(stroke, 19, 9, 19, 22);
            } else {
                g.DrawArc(stroke, 7, 7, 17, 17, -48, 276);
                g.DrawLine(stroke, 15.5f, 5.5f, 15.5f, 15);
            }
            IntPtr handle = image.GetHicon();
            try {
                using (Icon temp = Icon.FromHandle(handle)) { return (Icon)temp.Clone(); }
            } finally { DestroyIcon(handle); }
        }
    }
}
'@
}

function Update-IdleClock {
    param([hashtable] $State, [string] $Sample, [long] $Now)
    # Poredimo samo promene. Windows vreme ulaza može da preskoči ili krene unazad.
    # Posle spavanja ili zastoja ne gasimo računar na osnovu stare provere.
    if (!$Sample -or $Sample -cne $State.Sample -or ($Now - $State.Poll) -gt 5000) {
        $State.Start = $Now
    }
    $State.Sample = $Sample
    $State.Poll = $Now
    return ($Now - $State.Start)
}

function New-StatusLabel {
    param([int] $Y, [int] $Height, [int] $Size, [string] $Color)
    $label = [System.Windows.Forms.Label]::new()
    $label.SetBounds(15, $Y, 410, $Height)
    $label.TextAlign = 'MiddleCenter'
    $label.Font = [System.Drawing.Font]::new('Segoe UI', $Size, [System.Drawing.FontStyle]::Regular, 'Pixel')
    $label.ForeColor = [System.Drawing.ColorTranslator]::FromHtml($Color)
    $form.Controls.Add($label)
    return $label
}

function New-WindowButton {
    param([int] $X, [string] $Text, [string] $Background, [string] $Foreground)
    $button = [System.Windows.Forms.Button]::new()
    $button.SetBounds($X, 210, 182, 44)
    $button.Text = $Text
    $button.FlatStyle = 'Flat'
    $button.FlatAppearance.BorderSize = 0
    $button.BackColor = [System.Drawing.ColorTranslator]::FromHtml($Background)
    $button.ForeColor = [System.Drawing.ColorTranslator]::FromHtml($Foreground)
    $button.Font = [System.Drawing.Font]::new('Segoe UI', 16, 'Regular', 'Pixel')
    $form.Controls.Add($button)
    return $button
}

function New-MonitorWindow {
    $form = [System.Windows.Forms.Form]::new()
    $form.Text = if ($Ukljuci) { 'Automatsko gašenje' } else { 'Proba bez gašenja' }
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedSingle'
    $form.MaximizeBox = $false
    $form.ClientSize = [System.Drawing.Size]::new(440, 304)
    $form.BackColor = [System.Drawing.Color]::White
    $form.AutoScaleMode = 'None'
    $title = New-StatusLabel 16 32 19 '#165E57'
    $time = New-StatusLabel 48 76 54 '#172C42'
    $hint = New-StatusLabel 130 60 16 '#43566A'
    $pause = New-WindowButton 32 'Pauziraj' '#165E57' '#FFFFFF'
    $pause.Add_Click({ Switch-MonitorPause })
    $close = New-WindowButton 226 'Sakrij' '#E7F2F0' '#165E57'
    if (!$Ukljuci) { $close.Text = 'Zatvori probu' }
    $close.Add_Click({ $this.FindForm().Close() })
    $footer = New-StatusLabel 266 24 13 '#586C7C'
    $footer.Text = 'copyright S.Pitulic 2026'
    $form.Add_Shown({ $this.ActiveControl = $null })
    $form.Add_Resize({
        if ($this.WindowState -eq 'Minimized') { $this.Hide() }
    })
    $form.Add_FormClosing({
        if ($Ukljuci -and !$state.Stopping -and $_.CloseReason -eq 'UserClosing') {
            $_.Cancel = $true
            $this.Hide()
        } else {
            Stop-Monitor
        }
    })
    return @{
        Form = $form; Title = $title; Time = $time; Hint = $hint; Pause = $pause
        Warning = $false; AutoShown = $false; DisplayKey = ''
    }
}

function Initialize-Tray {
    $view.Icons = @{
        Active = [PowerIcon]::Create('#008579', $false)
        Paused = [PowerIcon]::Create('#BE6505', $true)
        Warning = [PowerIcon]::Create('#C33535', $false)
    }
    $view.Menu = [System.Windows.Forms.ContextMenuStrip]::new()
    $view.Menu.ShowImageMargin = $false
    $view.Status = $view.Menu.Items.Add('Automatsko gašenje')
    $view.Status.Enabled = $false
    [void]$view.Menu.Items.Add([System.Windows.Forms.ToolStripSeparator]::new())
    $view.Menu.Items.Add('Prikaži').Add_Click({ Show-MonitorWindow })
    $view.PauseItem = $view.Menu.Items.Add('Pauziraj odbrojavanje')
    $view.PauseItem.Add_Click({ Switch-MonitorPause })
    [void]$view.Menu.Items.Add([System.Windows.Forms.ToolStripSeparator]::new())
    $view.Menu.Items.Add('Izađi').Add_Click({ Stop-Monitor })
    $view.Tray = [System.Windows.Forms.NotifyIcon]::new()
    $view.Tray.ContextMenuStrip = $view.Menu
    $view.Tray.Add_MouseDoubleClick({
        if ($_.Button -eq 'Left') { Show-MonitorWindow }
    })
}

function Show-MonitorWindow {
    $view.AutoShown = $false
    $view.Form.WindowState = 'Normal'
    $view.Form.Show()
    $view.Form.Activate()
}

function Switch-MonitorPause {
    $state.Paused = !$state.Paused
    # Nastavak je korisnička aktivnost. Uvek ostavljamo ceo novi interval.
    $state.Sample = ''
    Update-Monitor
}

function Stop-Monitor {
    if ($state.Stopping) { return }
    $state.Stopping = $true
    $timer.Stop()
    $view.Tray.Visible = $false
    $context.ExitThread()
}

function Show-Countdown {
    param($View, [int] $Left, [bool] $Unavailable)
    $key = "$Left/$Unavailable/$($state.Paused)"
    if ($key -eq $View.DisplayKey) { return }
    $View.DisplayKey = $key
    $warn = !$state.Paused -and !$Unavailable -and $Left -le $warningSeconds -and $Left -gt 0
    if ($warn -ne $View.Warning) {
        $View.Warning = $warn
        $View.Form.TopMost = $warn -and $Ukljuci
        if ($warn -and $Ukljuci) {
            $View.AutoShown = !$View.Form.Visible
            $View.Form.WindowState = 'Normal'
            $View.Form.Show()
        } elseif ($View.AutoShown) {
            $View.Form.Hide()
            $View.AutoShown = $false
        }
    }
    $mode = if ($state.Paused -or $Unavailable) { 'Paused' } elseif ($warn) { 'Warning' } else { 'Active' }
    if ($mode -ne $View.Mode) {
        $View.Mode = $mode
        $View.Tray.Icon = $View.Icons[$mode]
        $View.Form.Icon = $View.Icons[$mode]
    }
    $View.Pause.Text = if ($state.Paused) { 'Nastavi' } else { 'Pauziraj' }
    $View.PauseItem.Text = "$($View.Pause.Text) odbrojavanje"
    $View.Time.ForeColor = if ($warn) { [System.Drawing.Color]::Firebrick } else { [System.Drawing.Color]::FromArgb(23,44,66) }
    $View.Time.Text = [TimeSpan]::FromSeconds($Left).ToString('hh\:mm\:ss')
    if ($state.Paused) {
        $View.Title.Text = 'Odbrojavanje je pauzirano'
        $View.Time.Text = 'Pauza'
        $View.Hint.Text = if ($Ukljuci) {
            "Računar se neće automatski ugasiti.`nNastavkom kreće novi sat."
        } else { 'Kliknite na „Nastavi“ za novu probu.' }
    } elseif ($Unavailable) {
        $View.Title.Text = 'Odbrojavanje je pauzirano'
        $View.Time.Text = '--:--:--'
        $View.Hint.Text = "Aktivna radna površina nije dostupna.`nGašenje je privremeno obustavljeno."
    } elseif (!$Ukljuci -and $Left -eq 0) {
        $View.Title.Text = 'Proba je završena bez gašenja'
        $View.Hint.Text = "Za novu probu pomerite miš`nili pritisnite Shift."
    } elseif (!$Ukljuci) {
        $View.Title.Text = 'Proba od 30 sekundi bez gašenja'
        $View.Hint.Text = "Pomerite miš ili pritisnite Shift preko veze.`nTajmer treba da se vrati na 30 sekundi."
    } elseif ($warn) {
        $View.Title.Text = 'Računar će se uskoro ugasiti'
        $View.Hint.Text = "Pomerite miš ili pritisnite Shift`nda odložite gašenje za još sat vremena."
    } else {
        $View.Title.Text = 'Preostalo vreme do gašenja'
        $View.Hint.Text = "Svaki pokret miša ili pritisak na taster`npokreće novo odbrojavanje od sat vremena."
    }
    $status = if ($state.Paused) { 'Pauza' } elseif ($Unavailable) { 'Čeka radnu površinu' } else { $View.Time.Text }
    $View.Status.Text = "$($View.Form.Text)  ·  $status"
    $View.Tray.Text = $View.Status.Text
}

function Update-Monitor {
    if ($state.Stopping) { return }
    if ($state.Paused) {
        Show-Countdown $view $limitSeconds $false
        return
    }
    $sample = [DesktopActivity]::Read()
    $idle = Update-IdleClock $state $sample $clock.ElapsedMilliseconds
    $left = [Math]::Max(0, ($limitSeconds - [int][Math]::Floor($idle / 1000)))
    Show-Countdown $view $left (!$sample)
    if (!$Ukljuci -or !$sample -or $left -gt 0) { return }

    # Neposredno pre gašenja proveravamo da li se korisnik vratio.
    $last = [DesktopActivity]::Read()
    $idle = Update-IdleClock $state $last $clock.ElapsedMilliseconds
    if (!$last -or $idle -lt ($limitSeconds * 1000) -or $stopSignal.WaitOne(0)) { return }
    $timer.Stop()
    & "$env:SystemRoot\System32\shutdown.exe" /s /t 0 /d p:0:0
    if ($LASTEXITCODE -ne 0) { throw "Windows nije prihvatio zahtev za gašenje (kod $LASTEXITCODE)." }
    Stop-Monitor
}

$mutex = $timer = $view = $context = $stopSignal = $null
try {
    $created = $false
    $mutex = [System.Threading.Mutex]::new($false, 'Local\AutomatskoGasenje60min', [ref]$created)
    if (!$created) {
        [void][System.Windows.Forms.MessageBox]::Show('Program već radi. Potražite ikonicu pored sata ili pod strelicom za skrivene ikonice. Za promenu režima izaberite „Izađi“.', 'Automatsko gašenje')
        return
    }
    Initialize-Desktop
    $limitSeconds = if ($Ukljuci) { 3600 } else { 30 }
    $warningSeconds = if ($Ukljuci) { 60 } else { 10 }
    $state = @{ Sample = ''; Start = 0L; Poll = 0L; Paused = $false; Stopping = $false }
    $context = [System.Windows.Forms.ApplicationContext]::new()
    $view = New-MonitorWindow
    Initialize-Tray
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $timer = [System.Windows.Forms.Timer]::new()
    $timer.Interval = 500
    $timer.Add_Tick({
        try {
            if ($stopSignal.WaitOne(0)) { Stop-Monitor } else { Update-Monitor }
        }
        catch {
            Stop-Monitor
            [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Praćenje je zaustavljeno')
        }
    })
    Update-Monitor
    $view.Tray.Visible = $true
    if (!$Ukljuci) { Show-MonitorWindow }
    # Instalacija može da zatvori samo ovu aplikaciju u tekućoj sesiji.
    $stopSignal = [System.Threading.EventWaitHandle]::new($false, 'ManualReset', 'Local\AutomatskoGasenje60min_Zatvori')
    $timer.Start()
    [System.Windows.Forms.Application]::Run($context)
} catch {
    [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Praćenje nije pokrenuto')
} finally {
    if ($timer) { $timer.Dispose() }
    if ($view.Tray) { $view.Tray.Dispose() }
    if ($view.Menu) { $view.Menu.Dispose() }
    if ($view) { $view.Form.Dispose() }
    if ($view.Icons) { foreach ($icon in $view.Icons.Values) { $icon.Dispose() } }
    if ($context) { $context.Dispose() }
    if ($stopSignal) { $stopSignal.Dispose() }
    if ($mutex) { $mutex.Dispose() }
}
