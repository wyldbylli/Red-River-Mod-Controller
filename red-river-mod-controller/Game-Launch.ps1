function Resolve-IRRGameFolder([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'Select Find game or Browse to connect the installation.' }
    $root=[IO.Path]::GetFullPath($Path.Trim())
    foreach ($candidate in @($root,(Join-Path $root 'Test_C'))) {
        if ([IO.File]::Exists((Join-Path $candidate 'Binaries\Win64\Test_C-Win64-Shipping.exe')) -or
            [IO.Directory]::Exists((Join-Path $candidate 'Binaries\Win64\ue4ss\Mods'))) {
            return $candidate
        }
    }
    throw 'Choose the Incursion Red River installation folder or its Test_C folder.'
}

function Find-IRRSteamGame([string[]]$SteamRoots) {
    if (!$SteamRoots) {
        function Read-SteamRegistry([string]$Key,[string]$Name) {
            try { Get-ItemPropertyValue -LiteralPath $Key -Name $Name -ErrorAction Stop } catch {}
        }
        $SteamRoots=@(
            (Read-SteamRegistry 'HKCU:\Software\Valve\Steam' 'SteamPath')
            (Read-SteamRegistry 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' 'InstallPath')
            (Read-SteamRegistry 'HKLM:\SOFTWARE\Valve\Steam' 'InstallPath')
            (Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Steam')
        )
    }
    $seen=@{}
    foreach ($steam in $SteamRoots) {
        if ([string]::IsNullOrWhiteSpace($steam)) { continue }
        $libraries=@($steam)
        $catalog=Join-Path $steam 'steamapps\libraryfolders.vdf'
        if ([IO.File]::Exists($catalog)) {
            try {
                foreach ($match in [regex]::Matches([IO.File]::ReadAllText($catalog),'(?m)^\s*"path"\s*"((?:\\.|[^"\\])+)"')) {
                    $libraries += $match.Groups[1].Value.Replace('\\','\').Replace('\"','"')
                }
            } catch {}
        }
        foreach ($library in $libraries) {
            if ($seen.ContainsKey($library)) { continue }
            $seen[$library]=$true
            try {
                $apps=Join-Path $library 'steamapps'
                $manifest=Join-Path $apps 'appmanifest_2116120.acf'
                if (![IO.File]::Exists($manifest)) { continue }
                $match=[regex]::Match([IO.File]::ReadAllText($manifest),'(?m)^\s*"installdir"\s*"([^"]+)"')
                if (!$match.Success -or $match.Groups[1].Value -match '[\\/]' -or $match.Groups[1].Value -in @('.','..')) { continue }
                return Resolve-IRRGameFolder (Join-Path (Join-Path $apps 'common') $match.Groups[1].Value)
            } catch { continue }
        }
    }
}

function Get-IRRLaunchUri([string]$Game) {
    $install=Get-Item -LiteralPath (Split-Path -Parent $Game)
    $library=$install.Parent
    if ($library.Name -ine 'common' -or $library.Parent.Name -ine 'steamapps') {
        throw 'Launch requires the Test_C folder from your Steam installation.'
    }
    $manifest=Join-Path $library.Parent.FullName 'appmanifest_2116120.acf'
    if (!(Test-Path -LiteralPath $manifest -PathType Leaf)) { throw 'Steam installation information for Incursion: Red River was not found.' }
    $data=[IO.File]::ReadAllText($manifest)
    $folder=[regex]::Match($data,'(?m)^\s*"installdir"\s*"([^"]+)"')
    if (!$folder.Success -or $folder.Groups[1].Value -ine $install.Name) {
        throw 'That folder does not match the active Incursion: Red River Steam installation.'
    }
    'steam://rungameid/2116120'
}

function Test-IRRRunning {
    [bool](Get-Process -Name 'Test_C*' -ErrorAction SilentlyContinue | Select-Object -First 1)
}

function Get-SelectionChanges([object[]]$Entries,[object[]]$Selection,[switch]$DisableUnlisted) {
    $wanted=@{}
    foreach ($item in $Selection) { $wanted[$item.Path]=[bool]$item.Enabled }
    foreach ($entry in $Entries) {
        if ($wanted.ContainsKey($entry.Path)) { $enabled=$wanted[$entry.Path] }
        elseif ($DisableUnlisted) { $enabled=$false }
        else { continue }
        if ($enabled -ne $entry.Enabled) { [pscustomobject]@{Entry=$entry;Enabled=$enabled} }
    }
}

function Write-ManagerJson([string]$Path,$Data) {
    $temp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        $json=$Data | ConvertTo-Json -Depth 10
        [IO.File]::WriteAllText($temp,$json,[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temp,$Path,[NullString]::Value) }
        else { [IO.File]::Move($temp,$Path) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Get-ExternalLoaderNotice([string]$Game) {
    $mods=Join-Path $Game 'Binaries\Win64\ue4ss\Mods'
    $ini=Join-Path $Game 'Binaries\Win64\ue4ss\UE4SS-settings.ini'
    if ($env:UE4SS_MODS_PATHS) { return 'UE4SS has additional mod directories configured.' }
    if ([IO.File]::Exists($ini)) {
        $settings=[IO.File]::ReadAllText($ini)
        if ($settings -match '(?mi)^[ \t]*[+]?ModsFolderPaths[ \t]*=[ \t]*[^;#\s]' -or
            $settings -match '(?mi)^[ \t]*ControllingModsTxt[ \t]*=[ \t]*[^;#\s]') {
            return 'UE4SS has a custom mod directory or controlling mods.txt configured.'
        }
    }
    $manifest=Join-Path $mods 'mods.txt'
    if ([IO.File]::Exists($manifest) -and [IO.File]::ReadAllText($manifest) -match '(?m)^[ \t]*[^;#\s][^:\r\n]*:[ \t]*1\b') {
        return 'UE4SS also enables entries through mods.txt.'
    }
}
function Start-VanillaSelection([string]$Game,[string]$JournalPath) {
    if ([IO.File]::Exists($JournalPath)) { throw 'A previous no-mods launch still needs to restore its selection.' }
    $notice=Get-ExternalLoaderNotice $Game
    if ($notice) { throw "$notice This manager can only disable entries it controls." }
    $entries=@(Get-ModEntries $Game)
    $journal=[pscustomobject]@{
        Game=$Game
        ObservedGame=$false
        Selection=@(foreach ($entry in $entries) { @{Path=$entry.Path;Enabled=$entry.Enabled} })
    }
    Write-ManagerJson $JournalPath $journal
    $changes=@(Get-SelectionChanges $entries @() -DisableUnlisted)
    [void](Set-ModEntries $changes)
    $journal
}

function Restore-VanillaSelection([string]$JournalPath) {
    if (![IO.File]::Exists($JournalPath)) { return }
    if (Test-IRRRunning) { throw 'Close the game before restoring mods.' }
    $journal=[IO.File]::ReadAllText($JournalPath) | ConvertFrom-Json
    $entries=@(Get-ModEntries $journal.Game)
    $changes=@(Get-SelectionChanges $entries @($journal.Selection))
    [void](Set-ModEntries $changes)
    [IO.File]::Delete($JournalPath)
}
