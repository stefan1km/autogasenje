# AutomatskoGasenje60min - ekran za prijavu
param([switch] $Pokreni)

$ErrorActionPreference = 'Stop'
if (!$Pokreni -or ![Security.Principal.WindowsIdentity]::GetCurrent().IsSystem -or
    [Diagnostics.Process]::GetCurrentProcess().SessionId -ne 0) {
    return
}

# Sistemski zadatak radi u sesiji 0. Ne koristi njen GetLastInputInfo
# jer ne predstavlja aktivnost na fizičkoj radnoj površini.
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class BootSession {
    private enum Connection { Active, Connected, Connecting, Shadow, Disconnected, Idle, Listen }
    [StructLayout(LayoutKind.Sequential)]
    private struct Entry {
        public int Id;
        public IntPtr Station;
        public Connection State;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct Info {
        public Connection State;
        public int Id;
        public uint InBytes, OutBytes, InFrames, OutFrames, CompressedIn, CompressedOut;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Station;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 17)] public string Domain;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 21)] public string User;
        public long Connected, Disconnected, LastInput, Logon, Current;
    }
    [DllImport("kernel32.dll")]
    private static extern int WTSGetActiveConsoleSessionId();
    [DllImport("wtsapi32.dll", ExactSpelling = true)]
    private static extern bool WTSEnumerateSessionsW(IntPtr server, int reserved, int version,
        out IntPtr entries, out int count);
    [DllImport("wtsapi32.dll", ExactSpelling = true)]
    private static extern bool WTSQuerySessionInformationW(IntPtr server, int id, int kind,
        out IntPtr buffer, out int size);
    [DllImport("wtsapi32.dll")]
    private static extern void WTSFreeMemory(IntPtr memory);

    // Brojimo samo kada je konzola na ekranu za prijavu.
    // I zaključana i prekinuta korisnička sesija zaustavljaju ovaj zadatak.
    public static string Read() {
        int console = WTSGetActiveConsoleSessionId();
        int count;
        IntPtr list;
        if (!WTSEnumerateSessionsW(IntPtr.Zero, 0, 1, out list, out count)) return null;
        bool found = false, transition = false;
        try {
            int stride = Marshal.SizeOf(typeof(Entry));
            for (int i = 0; i < count; i++) {
                Entry e = (Entry)Marshal.PtrToStructure(IntPtr.Add(list, i * stride), typeof(Entry));
                if (e.Id == 0 || e.State == Connection.Listen) continue;
                if (e.State == Connection.Active || e.State == Connection.Disconnected ||
                    e.State == Connection.Shadow) return "SignedIn";
                if (e.Id == console && e.State == Connection.Connected) found = true;
                else transition = true;
            }
        } finally { WTSFreeMemory(list); }
        if (!found || transition || console <= 0) return null;

        // Pre prijave neki sistemi ne objavljuju vreme unosa. Ako postoji,
        // svaka njegova promena daje korisniku još jedan sat.
        const int WTSSessionInfo = 24;
        long last = 0;
        int length;
        IntPtr buffer;
        if (WTSQuerySessionInformationW(IntPtr.Zero, console, WTSSessionInfo, out buffer, out length)) {
            try {
                if (length < Marshal.SizeOf(typeof(Info))) return null;
                Info info = (Info)Marshal.PtrToStructure(buffer, typeof(Info));
                if (!String.IsNullOrEmpty(info.User) || info.State == Connection.Active) return "SignedIn";
                if (info.Id != console || info.State != Connection.Connected) return null;
                if (info.LastInput > 0 && info.LastInput <= info.Current) last = info.LastInput;
            } finally { WTSFreeMemory(buffer); }
        }
        if (console != WTSGetActiveConsoleSessionId()) return null;
        return console + "/" + last;
    }
}
'@

function Watch-LoginScreen {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $previous = $null
    $start = $poll = 0L
    while ($true) {
        $sample = [BootSession]::Read()
        if ($sample -eq 'SignedIn') { return }
        $now = $clock.ElapsedMilliseconds
        if (!$sample -or $sample -cne $previous -or ($now - $poll) -gt 15000) {
            $start = $now
        }
        $previous = $sample
        $poll = $now
        if ($sample -and ($now - $start) -ge 3600000) {
            $check = [BootSession]::Read()
            if ($check -eq 'SignedIn') { return }
            if ($check -ceq $sample -and ($clock.ElapsedMilliseconds - $poll) -lt 15000) {
                & "$env:SystemRoot\System32\shutdown.exe" /s /t 0 /d p:0:0
                if ($LASTEXITCODE -ne 0) { throw "Windows nije prihvatio gašenje (kod $LASTEXITCODE)." }
                return
            }
            $previous = $null
        }
        Start-Sleep -Seconds 3
    }
}

Watch-LoginScreen
