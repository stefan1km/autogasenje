# AutomatskoGasenje60min - instalacija za tekuceg korisnika
param(
    [Parameter(Mandatory)][ValidateSet('Instaliraj', 'Ukloni')]
    [string] $Akcija,
    [switch] $Sistem
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

function New-BootTaskDefinition {
    param($Scheduler, [string] $Worker)
    $definition = $Scheduler.NewTask(0)
    $definition.RegistrationInfo.Source = 'SPitulic.AutomatskoGasenje.PrePrijave'
    $definition.RegistrationInfo.Author = 'S.Pitulic'
    $definition.RegistrationInfo.Description = 'Gašenje posle 60 minuta na ekranu za prijavu. Zadatak završava rad čim se korisnik prijavi.'
    $definition.Principal.UserId = 'S-1-5-18'
    $definition.Principal.LogonType = 5  # servisni nalog
    $definition.Settings.MultipleInstances = 2  # preskoči ako već radi
    $definition.Settings.DisallowStartIfOnBatteries = $false
    $definition.Settings.StopIfGoingOnBatteries = $false
    $definition.Settings.WakeToRun = $false
    $definition.Settings.AllowDemandStart = $false
    $definition.Settings.ExecutionTimeLimit = 'PT0S'
    $boot = $definition.Triggers.Create(8)
    $boot.Enabled = $true
    # Dodatni okidač za brzo pokretanje (Fast Startup), bez buđenja iz sna.
    $hybrid = $definition.Triggers.Create(0)
    $hybrid.Subscription = '<QueryList><Query Id="0" Path="System"><Select Path="System">*[System[Provider[@Name="Microsoft-Windows-Kernel-Boot"] and EventID=27] and EventData[Data[@Name="BootType"]="1"]]</Select></Query></QueryList>'
    $hybrid.Enabled = $true
    $action = $definition.Actions.Create(0)
    $action.Path = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $action.WorkingDirectory = [Environment]::SystemDirectory
    $action.Arguments = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "' + $Worker + '" -Pokreni'
    return $definition
}

function Set-BootInstallation {
    $identity = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if (!$identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Za podešavanje rada pre prijave potrebna su administratorska prava.'
    }
    $name = 'Automatsko gasenje - pre prijave (60 min)'
    $folder = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'AutomatskoGasenje60min'
    $worker = Join-Path $folder 'PrePrijave.ps1'
    $scheduler = New-Object -ComObject Schedule.Service
    $scheduler.Connect()
    $root = $scheduler.GetFolder('\')
    $existing = $root.GetTasks(1) | Where-Object { $_.Name -eq $name }
    if ($existing -and $existing.Definition.RegistrationInfo.Source -ne 'SPitulic.AutomatskoGasenje.PrePrijave') {
        throw 'U planeru već postoji drugi zadatak sa tim imenom.'
    }
    $marker = '# AutomatskoGasenje60min - ekran za prijavu'
    if (Test-Path -LiteralPath $folder) {
        if (((Get-Item -LiteralPath $folder -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            !(Test-Path -LiteralPath $worker -PathType Leaf) -or
            ((Get-Item -LiteralPath $worker -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            (Get-Content -LiteralPath $worker -TotalCount 1) -ne $marker) {
            throw "Ne mogu da potvrdim da folder $folder pripada ovoj instalaciji."
        }
    }
    if ($Akcija -eq 'Ukloni') {
        if ($existing) {
            if ($existing.State -eq 4) { $existing.Stop(0) }
            $root.DeleteTask($name, 0)
        }
        if (Test-Path -LiteralPath $worker) {
            Remove-Item -LiteralPath $worker
            if (!(Get-ChildItem -LiteralPath $folder -Force)) { [IO.Directory]::Delete($folder) }
        }
        return
    }

    # Zadatak sa sistemskim pravima koristi samo zaštićenu kopiju iz Program Files.
    $source = Join-Path $PSScriptRoot 'PrePrijave.ps1'
    if ((Get-Content -LiteralPath $source -TotalCount 1) -ne $marker) {
        throw 'Proverite da li je PrePrijave.ps1 iz istog paketa.'
    }
    $definition = New-BootTaskDefinition $scheduler $worker
    [void][IO.Directory]::CreateDirectory($folder)
    Copy-Item -LiteralPath $source -Destination $worker -Force
    $registered = $root.RegisterTaskDefinition($name, $definition, 6, 'SYSTEM', $null, 5)
    if (!$registered.Enabled -or $registered.Definition.Triggers.Count -ne 2) {
        throw 'Windows nije potvrdio zadatak za pokretanje pre prijave.'
    }
}

function Invoke-BootSetup {
    # Samo sistemski deo dobija administratorska prava. Ikonica i prečica
    # ostaju na nalogu korisnika koji je otvorio instalaciju.
    $engine = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $arguments = '-NoProfile -STA -ExecutionPolicy RemoteSigned -File "' + $PSCommandPath + '" -Akcija ' + $Akcija + ' -Sistem'
    $process = Start-Process -FilePath $engine -ArgumentList $arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru
    try {
        if ($process.ExitCode -ne 0) { throw 'Podešavanje rada pre prijave nije završeno.' }
    } finally { $process.Dispose() }
}

function Stop-CurrentMonitor {
    # Ne prekidamo druge PowerShell procese. Program sam zatvara svoju ikonicu.
    $signal = $null
    if ([Threading.EventWaitHandle]::TryOpenExisting('Local\AutomatskoGasenje60min_Zatvori', [ref]$signal)) {
        try { [void]$signal.Set() } finally { $signal.Dispose() }
    }
    for ($i = 0; $i -lt 40; $i++) {
        $lock = $null
        if (![Threading.Mutex]::TryOpenExisting('Local\AutomatskoGasenje60min', [ref]$lock)) { return }
        $lock.Dispose()
        Start-Sleep -Milliseconds 125
    }
    throw 'Prvo zatvorite prethodnu verziju programa za automatsko gašenje pa pokušajte ponovo.'
}

function Start-InstalledMonitor {
    $process = Start-Process -FilePath $engine -ArgumentList $arguments -WorkingDirectory $LocalData -WindowStyle Hidden -PassThru
    try {
        for ($i = 0; $i -lt 150; $i++) {
            if ($process.HasExited) { break }
            $signal = $null
            if ([Threading.EventWaitHandle]::TryOpenExisting('Local\AutomatskoGasenje60min_Zatvori', [ref]$signal)) {
                $signal.Dispose()
                return
            }
            Start-Sleep -Milliseconds 100
        }
    } finally {
        $process.Dispose()
    }
    throw 'Nije potvrđeno pokretanje programa. Proverite da li Windows dozvoljava pokretanje skripte Gasenje.ps1.'
}

function Set-MonitorInstallation {
    param([string] $LocalData, [string] $Startup, [string] $Source)
    if (!$LocalData -or !$Startup) { throw 'Windows nije vratio putanje za korisnički nalog.' }
    $folder = Join-Path $LocalData 'AutomatskoGasenje'
    $file = Join-Path $folder 'Gasenje.ps1'
    $setup = Join-Path $folder 'Podesavanje.ps1'
    $linkName = 'Automatsko gasenje.lnk'
    $linkPath = Join-Path $Startup $linkName
    $engine = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $arguments = '-NoProfile -STA -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "' + $file + '" -Ukljuci'
    # Na dugim putanjama Windows skraćuje očitane argumente prečice.
    if ($arguments.Length -gt 259) {
        $arguments = $arguments.Replace($file, '.\AutomatskoGasenje\Gasenje.ps1')
    }
    $files = @('Podesavanje.ps1', 'Gasenje.ps1', 'Ukloni.cmd')
    $exists = Test-Path -LiteralPath $folder
    if ($exists) {
        $attributes = (Get-Item -LiteralPath $folder -Force).Attributes
        if (($attributes -band [IO.FileAttributes]::ReparsePoint) -or
            !(Test-Path -LiteralPath $setup -PathType Leaf) -or
            (Get-Content -LiteralPath $setup -TotalCount 1) -ne '# AutomatskoGasenje60min - instalacija za tekuceg korisnika') {
            throw "Folder $folder već postoji i ne pripada ovoj instalaciji."
        }
    }

    # Shell.Application čuva i slova poput č, ć i đ u putanji korisničkog profila.
    $shell = New-Object -ComObject Shell.Application
    $hasLink = Test-Path -LiteralPath $linkPath
    if ($hasLink) {
        $link = $shell.NameSpace($Startup).ParseName($linkName).GetLink
        if ($link.Path -ne $engine -or $link.Arguments -ne $arguments -or $link.WorkingDirectory -ne $LocalData) {
            throw "Već postoji druga prečica sa istim imenom u folderu $Startup."
        }
    }
    if ($Akcija -eq 'Ukloni') {
        if (!$exists -and !$hasLink) { return 'Program nije instaliran za ovog korisnika.' }
        Stop-CurrentMonitor
        if ($hasLink) { Remove-Item -LiteralPath $linkPath }
        if ($exists) {
            foreach ($name in 'Gasenje.ps1', 'Ukloni.cmd', 'Podesavanje.ps1') {
                $path = Join-Path $folder $name
                if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path }
            }
            if (!(Get-ChildItem -LiteralPath $folder -Force)) { [IO.Directory]::Delete($folder) }
        }
        return 'Program je zaustavljen i uklonjen. Neće se pokretati pri sledećoj prijavi.'
    }

    foreach ($name in $files) {
        if (!(Test-Path -LiteralPath (Join-Path $Source $name) -PathType Leaf)) {
            throw "Nedostaje $name. Raspakujte ceo ZIP pre instalacije."
        }
    }
    Stop-CurrentMonitor
    [void][IO.Directory]::CreateDirectory($folder)
    foreach ($name in $files) {
        $from = Join-Path $Source $name
        $to = Join-Path $folder $name
        if ($from -ne $to) { Copy-Item -LiteralPath $from -Destination $to -Force }
    }
    [void][IO.Directory]::CreateDirectory($Startup)
    Start-InstalledMonitor
    $createdLink = $false
    try {
        if (!$hasLink) {
            [IO.File]::Open($linkPath, 'CreateNew', 'Write').Dispose()
            $createdLink = $true
            $link = $shell.NameSpace($Startup).ParseName($linkName).GetLink
        }
        $link.Path = $engine
        $link.Arguments = $arguments
        $link.WorkingDirectory = $LocalData
        $link.Description = 'Automatsko gašenje posle 60 minuta neaktivnosti'
        $link.ShowCommand = 7
        $link.Save($linkPath)
        $saved = $shell.NameSpace($Startup).ParseName($linkName).GetLink
        if ($saved.Path -ne $engine -or $saved.Arguments -ne $arguments -or $saved.WorkingDirectory -ne $LocalData) {
            throw 'Windows nije sačuvao ispravnu prečicu.'
        }
    } catch {
        Stop-CurrentMonitor
        if ($createdLink) { Remove-Item -LiteralPath $linkPath }
        throw
    }
    return "Program je uključen. Od sledećeg pokretanja Windowsa odbrojavanje radi i pre prijave.`n`nPosle prijave potražite tirkiznu ikonicu pored sata ili među skrivenim ikonicama. Desnim klikom možete da prikažete ili pauzirate tajmer."
}

$systemReady = $false
try {
    if ($Sistem) {
        Set-BootInstallation
        exit 0
    }
    if ($Akcija -eq 'Instaliraj') {
        foreach ($name in 'PrePrijave.ps1', 'Gasenje.ps1', 'Ukloni.cmd') {
            if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot $name) -PathType Leaf)) {
                throw "Nedostaje $name. Raspakujte ceo ZIP pre instalacije."
            }
        }
    }
    Invoke-BootSetup
    $systemReady = $true
    $message = Set-MonitorInstallation -LocalData ([Environment]::GetFolderPath('LocalApplicationData')) -Startup ([Environment]::GetFolderPath('Startup', 'DoNotVerify')) -Source $PSScriptRoot
    if ($Akcija -eq 'Ukloni') { $message = 'Uklonjeni su sistemski zadatak pre prijave i program za ovaj korisnički nalog.' }
    [void][System.Windows.Forms.MessageBox]::Show($message, 'Automatsko gašenje', 'OK', 'Information')
} catch {
    $reason = $_.Exception.Message
    if ($systemReady -and $Akcija -eq 'Instaliraj') {
        $reason += "`n`nPokretanje pre prijave je uključeno, ali podešavanje ikonice nije završeno. Za uklanjanje pokrenite Ukloni.cmd iz ovog paketa."
    } elseif ($systemReady) {
        $reason += "`n`nSistemski zadatak je uklonjen. Uklanjanje sa ovog korisničkog naloga nije završeno."
    }
    [void][System.Windows.Forms.MessageBox]::Show($reason, 'Podešavanje nije završeno', 'OK', 'Error')
    exit 1
}
