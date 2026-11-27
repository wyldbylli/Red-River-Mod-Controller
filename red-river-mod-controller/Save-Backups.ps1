function Get-IRRSaveLocation {
    $local=[Environment]::GetFolderPath('LocalApplicationData')
    [pscustomobject]@{
        SaveRoot=(Join-Path $local 'Test_C\Saved\SaveGames')
        BackupRoot=(Join-Path $local 'IRRModManager\SaveBackups')
    }
}

function Copy-IRRSaveDirectory([string]$Source,[string]$Target) {
    $dir=Get-Item -LiteralPath $Source
    if (!$dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a normal save directory: $Source"
    }
    [void][IO.Directory]::CreateDirectory($Target)
    foreach ($item in Get-ChildItem -LiteralPath $dir.FullName -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Save backup skipped because a linked item was found: $($item.Name)"
        }
        $dest=Join-Path $Target $item.Name
        if ($item.PSIsContainer) { Copy-IRRSaveDirectory $item.FullName $dest }
        else { [IO.File]::Copy($item.FullName,$dest,$false) }
    }
}

function New-IRRBackupPath([string]$BackupRoot,[string]$Kind) {
    [void][IO.Directory]::CreateDirectory($BackupRoot)
    $name=('{0}_{1}_{2}' -f (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'),$Kind,[guid]::NewGuid().ToString('N').Substring(0,8))
    Join-Path $BackupRoot $name
}

function New-IRRSaveBackup([string]$SaveRoot,[string]$BackupRoot,[ValidateSet('manual','launch')][string]$Kind='manual') {
    if (Test-IRRRunning) { throw 'Close Incursion: Red River before backing up saves.' }
    if (![IO.Directory]::Exists($SaveRoot)) { return }
    $destination=New-IRRBackupPath $BackupRoot $Kind
    $pending=$destination+'.partial'
    Copy-IRRSaveDirectory $SaveRoot (Join-Path $pending 'SaveGames')
    if (Test-IRRRunning) { throw 'The game started during backup. The incomplete backup was not added to the list.' }
    [IO.Directory]::Move($pending,$destination)
    $destination
}

function Get-IRRSaveBackups([string]$BackupRoot) {
    if (![IO.Directory]::Exists($BackupRoot)) { return }
    Get-ChildItem -LiteralPath $BackupRoot -Directory | Where-Object {
        !$_.Name.EndsWith('.partial') -and
        !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
        [IO.Directory]::Exists((Join-Path $_.FullName 'SaveGames'))
    } | Sort-Object Name -Descending
}

function Restore-IRRSaveBackup([string]$SaveRoot,[string]$BackupRoot,[string]$Snapshot) {
    if (Test-IRRRunning) { throw 'Close Incursion: Red River before restoring saves.' }
    $item=Get-Item -LiteralPath $Snapshot
    $root=(Get-Item -LiteralPath $BackupRoot).FullName
    if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $item.Parent.FullName -ine $root -or $item.Name.EndsWith('.partial')) {
        throw 'Choose a completed backup from the manager.'
    }
    $source=Join-Path $item.FullName 'SaveGames'
    $parent=Split-Path -Parent $SaveRoot
    [void][IO.Directory]::CreateDirectory($parent)
    $stage=Join-Path $parent ('SaveGames.restore-'+[guid]::NewGuid().ToString('N'))
    Copy-IRRSaveDirectory $source $stage
    if (Test-IRRRunning) { throw "The game started during restore preparation. Your active saves were left alone. Prepared copy: $stage" }
    $previous=$null
    if ([IO.Directory]::Exists($SaveRoot)) {
        $active=Get-Item -LiteralPath $SaveRoot
        if ($active.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'The active SaveGames directory is a link. It was left alone.' }
        $previous=New-IRRBackupPath $BackupRoot 'before-restore'
        [void][IO.Directory]::CreateDirectory($previous)
        [IO.Directory]::Move($SaveRoot,(Join-Path $previous 'SaveGames'))
    }
    try { [IO.Directory]::Move($stage,$SaveRoot) }
    catch {
        $failure=$_.Exception.Message
        if ($previous -and ![IO.Directory]::Exists($SaveRoot)) {
            try { [IO.Directory]::Move((Join-Path $previous 'SaveGames'),$SaveRoot) }
            catch { throw "Restore failed. The original saves are still here: $previous. $failure" }
        }
        throw "Restore failed. $failure"
    }
    $previous
}
