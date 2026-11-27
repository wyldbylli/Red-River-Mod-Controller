param([switch]$LibraryOnly, [switch]$SmokeTest, [string]$RefreshTestFolder)
$ErrorActionPreference = 'Stop'

function Get-ModEntries([string]$Game) {
    $Game = Resolve-IRRGameFolder $Game
$mods = Join-Path $Game 'Binaries\Win64\ue4ss\Mods'
    foreach ($dir in Get-ChildItem -LiteralPath $mods -Directory -ErrorAction SilentlyContinue) {
        if (($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                        (!(Test-Path -LiteralPath (Join-Path $dir.FullName 'Scripts\main.lua') -PathType Leaf) -and
             !(Test-Path -LiteralPath (Join-Path $dir.FullName 'dlls\main.dll') -PathType Leaf))) { continue }
        [pscustomobject]@{
            Name=$dir.Name; Group=$dir.Name; Type='UE4SS'; Path=$dir.FullName
            Enabled=(Test-Path -LiteralPath (Join-Path $dir.FullName 'enabled.txt') -PathType Leaf)
        }
    }
    $paks = Join-Path $Game 'Content\Paks'
    $seenPackages=@{}
    foreach ($folder in @($paks, (Join-Path $paks '~mods'))) {
        $parent = Get-Item -LiteralPath $folder -ErrorAction SilentlyContinue
        if (!$parent -or ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        foreach ($file in Get-ChildItem -LiteralPath $folder -File) {
            if (($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                $file.Name -notmatch '_P\.pak(?:\.disabled)?$' -or
                $file.Name -match '^pakchunk\d+.*-Windows(?:_P)?\.pak') { continue }
            $enabled = $file.Extension -eq '.pak'
            $path = if ($enabled) { $file.FullName } else { $file.FullName -replace '\.disabled$','' }
            if ($seenPackages.ContainsKey($path)) { throw "Both enabled and disabled copies exist for $path. Move one copy out of the game folder, then Reload." }
            $seenPackages[$path]=$true
            $group = [IO.Path]::GetFileNameWithoutExtension($path) -replace '^pakchunk\d+-','' -replace '(_Mod)?_P$',''
            [pscustomobject]@{Name=$group; Group=$group; Type='Game package'; Path=$path; Enabled=$enabled}
        }
    }
}

function Set-ModEntries([object[]]$Changes) {
    $plan = foreach ($change in $Changes) {
        $entry = $change.Entry
        if ($entry.Type -eq 'UE4SS') {
            $on = Join-Path $entry.Path 'enabled.txt'
            $off = Join-Path $entry.Path 'disabled.txt'
            $hasOn = Test-Path -LiteralPath $on
            $hasOff = Test-Path -LiteralPath $off
            if ($hasOn -and $hasOff) { throw "Both marker files exist for $($entry.Name). Resolve them before applying." }
            if ($hasOn -ne $entry.Enabled) { throw "$($entry.Name) changed on disk. Reload the list before applying." }
            if ($change.Enabled -and !$hasOn) {
                if ($hasOff) { @{From=$off; To=$on} } else { @{From=$null; To=$on} }
            } elseif (!$change.Enabled -and $hasOn) { @{From=$on; To=$off} }
        } else {
            $from = if ($change.Enabled) { $entry.Path + '.disabled' } else { $entry.Path }
            $to = if ($change.Enabled) { $entry.Path } else { $entry.Path + '.disabled' }
            if (!(Test-Path -LiteralPath $from -PathType Leaf)) { throw "$($entry.Name) changed on disk. Reload the list before applying." }
            @{From=$from; To=$to}
        }
    }
    $destinations = @{}
    foreach ($action in $plan) {
        if ($destinations.ContainsKey($action.To) -or (Test-Path -LiteralPath $action.To)) {
            throw "The destination already exists: $($action.To)"
        }
        $destinations[$action.To] = $true
    }
    $completed = [Collections.Generic.List[object]]::new()
    try {
        foreach ($action in $plan) {
            if ($action.From) {
                Rename-Item -LiteralPath $action.From -NewName ([IO.Path]::GetFileName($action.To))
            } else {
                New-Item -ItemType File -Path $action.To | Out-Null
            }
            $completed.Add($action)
        }
    } catch {
        $failure = $_.Exception.Message
        for ($i=$completed.Count-1; $i -ge 0; $i--) {
            $action = $completed[$i]
            try {
                if ($action.From) { Rename-Item -LiteralPath $action.To -NewName ([IO.Path]::GetFileName($action.From)) }
                else { Remove-Item -LiteralPath $action.To }
            } catch { $failure += " Rollback failed for $($action.To): $($_.Exception.Message)" }
        }
        throw $failure
    }
    $completed.Count
}

$radarOptions = @(
    @{Key='radar.VISIBLE'; Name='Show radar'; Kind='bool'}
    @{Key='radar.CORNER'; Name='Placement'; Kind='choice'; Choices=@('top-left','top-right','bottom-left','bottom-right','bottom-center')}
    @{Key='radar.RANGE_M'; Name='Range (m)'; Kind='number'; Min=25; Max=300}
    @{Key='radar.SIZE_PX'; Name='Size (px)'; Kind='number'; Min=120; Max=600}
    @{Key='radar.OFFSET_X'; Name='Horizontal offset (px)'; Kind='number'; Min=-1500; Max=1500}
    @{Key='radar.OFFSET_Y'; Name='Vertical offset (px)'; Kind='number'; Min=-1000; Max=1000}
    @{Key='radar.SHOW_TEXT'; Name='Show readouts'; Kind='bool'}
    @{Key='radar.TEXT_PLACEMENT'; Name='Readout placement'; Kind='choice'; Choices=@('below','above')}
    @{Key='radar.TEXT_SIZE'; Name='Readout font size'; Kind='number'; Min=6; Max=24}
    @{Key='radar.TEXT_OFFSET_X'; Name='Readout horizontal offset (px)'; Kind='number'; Min=-600; Max=600}
    @{Key='radar.TEXT_OFFSET_Y'; Name='Readout vertical offset (px)'; Kind='number'; Min=-600; Max=600}
    @{Key='radar.TEXT_ALPHA'; Name='Readout opacity'; Kind='number'; Min=0.1; Max=1; Decimal=$true}
    @{Key='radar.SHOW_ENEMIES'; Name='Show enemies'; Kind='bool'}
    @{Key='radar.SHOW_CORPSES'; Name='Show bodies'; Kind='bool'}
)
. (Join-Path $PSScriptRoot 'Mod-Settings.ps1')
. (Join-Path $PSScriptRoot 'Game-Launch.ps1')
. (Join-Path $PSScriptRoot 'Save-Backups.ps1')
if ($LibraryOnly) { return }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$theme=@{
    Window=[Drawing.Color]::FromArgb(22,25,30)
    Surface=[Drawing.Color]::FromArgb(32,37,44)
    Alternate=[Drawing.Color]::FromArgb(37,43,51)
    Border=[Drawing.Color]::FromArgb(57,66,77)
    Text=[Drawing.Color]::FromArgb(232,237,242)
    Muted=[Drawing.Color]::FromArgb(170,183,196)
    Selection=[Drawing.Color]::FromArgb(49,70,88)
    Primary=[Drawing.Color]::FromArgb(33,98,102)
    Hover=[Drawing.Color]::FromArgb(57,76,89)
}
function Set-DarkTheme([Windows.Forms.Control]$Control) {
    $Control.ForeColor=$theme.Text
    if ($Control -is [Windows.Forms.DataGridView]) {
        $Control.BackgroundColor=$theme.Surface
        $Control.GridColor=$theme.Border
        $Control.BorderStyle='None'
        $Control.CellBorderStyle='SingleHorizontal'
        $Control.EnableHeadersVisualStyles=$false
        $Control.ColumnHeadersBorderStyle='Single'
        $Control.ColumnHeadersHeight=31
        $Control.RowTemplate.Height=29
        $Control.DefaultCellStyle.BackColor=$theme.Surface
        $Control.DefaultCellStyle.ForeColor=$theme.Text
        $Control.DefaultCellStyle.SelectionBackColor=$theme.Selection
        $Control.DefaultCellStyle.SelectionForeColor=$theme.Text
        $Control.AlternatingRowsDefaultCellStyle.BackColor=$theme.Alternate
        $Control.ColumnHeadersDefaultCellStyle.BackColor=$theme.Window
        $Control.ColumnHeadersDefaultCellStyle.ForeColor=$theme.Muted
        $Control.ColumnHeadersDefaultCellStyle.SelectionBackColor=$theme.Window
    } elseif ($Control -is [Windows.Forms.Button]) {
        $Control.UseVisualStyleBackColor=$false
        $Control.FlatStyle='Flat'
        $Control.FlatAppearance.BorderColor=$theme.Border
        $Control.FlatAppearance.MouseOverBackColor=$theme.Hover
        $Control.BackColor=if ($Control.Text -in @('Apply changes','Launch with mods','Save settings')) { $theme.Primary } else { $theme.Surface }
    } elseif ($Control -is [Windows.Forms.TextBox] -or $Control -is [Windows.Forms.ComboBox]) {
        $Control.BackColor=$theme.Surface
        if ($Control -is [Windows.Forms.ComboBox]) { $Control.FlatStyle='Flat' }
    } else {
        $Control.BackColor=$theme.Window
    }
    foreach ($child in $Control.Controls) { Set-DarkTheme $child }
}

$stateFile = Join-Path $PSScriptRoot 'manager-state.json'
$state = @{Game=''; PreviousGame=''; Previous=$null; Profiles=@(); BackupOnLaunch=$false}
if (Test-Path -LiteralPath $stateFile) {
    try {
        $old = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
        if ($old.Game) { $state.Game = $old.Game }
        $state.PreviousGame = $old.PreviousGame
        $state.Previous = $old.Previous
        $state.BackupOnLaunch = $old.BackupOnLaunch -eq $true
        $state.Profiles = @($old.Profiles | Where-Object { $_ -and $_.Name -and $_.Game })
    } catch {}
}
function Save-State { Write-ManagerJson $stateFile $state }
$vanillaJournal=Join-Path $PSScriptRoot 'manager-vanilla.json'

$form = [Windows.Forms.Form]::new()
$form.Text = 'Red River Mod Controller v1.4.2'
$form.Size = [Drawing.Size]::new(1040,680)
$form.MinimumSize = [Drawing.Size]::new(780,460)
$form.StartPosition = 'CenterScreen'
$form.Font = [Drawing.Font]::new('Segoe UI', 10)
$form.Padding = [Windows.Forms.Padding]::new(16)
$layout = [Windows.Forms.TableLayoutPanel]::new()
$layout.Dock = 'Fill'
$layout.ColumnCount = 1
$layout.RowCount = 6
foreach ($height in @(34,42,0,42,44,32)) {
    $style = if ($height) { [Windows.Forms.RowStyle]::new('Absolute',$height) } else { [Windows.Forms.RowStyle]::new('Percent',100) }
    $layout.RowStyles.Add($style) | Out-Null
}
$form.Controls.Add($layout)
$heading = [Windows.Forms.Label]::new()
$heading.Text = 'Installed mods'
$heading.Font = [Drawing.Font]::new('Segoe UI',17,[Drawing.FontStyle]::Bold)
$heading.Dock = 'Fill'
$head=[Windows.Forms.TableLayoutPanel]::new()
$head.Dock='Fill'
$head.ColumnCount=2
[void]$head.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',100))
[void]$head.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute',146))
$head.Controls.Add($heading,0,0)
$backupButton=[Windows.Forms.Button]::new()
$backupButton.Text='Save backups'
$backupButton.Dock='Fill'
$head.Controls.Add($backupButton,1,0)
$layout.Controls.Add($head,0,0)

$location = [Windows.Forms.TableLayoutPanel]::new()
$location.Dock = 'Fill'
$location.ColumnCount = 4
$location.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',100)) | Out-Null
$location.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute',106)) | Out-Null
$location.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute',86)) | Out-Null
$location.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute',86)) | Out-Null
$layout.Controls.Add($location,0,1)
$pathBox = [Windows.Forms.TextBox]::new()
$pathBox.Text = $state.Game
$pathBox.Dock = 'Fill'
$location.Controls.Add($pathBox,0,0)

function New-Button([string]$Text,[int]$Width) {
    $button = [Windows.Forms.Button]::new()
    $button.Text = $Text
    $button.Size = [Drawing.Size]::new($Width,31)
    $button
}
$findGame = New-Button 'Find game' 100
$browse = New-Button 'Browse' 80
$refresh = New-Button 'Reload' 80
$location.Controls.Add($findGame,1,0)
$location.Controls.Add($browse,2,0)
$location.Controls.Add($refresh,3,0)

$list = [Windows.Forms.DataGridView]::new()
$list.Dock = 'Fill'
$list.BackgroundColor = [Drawing.Color]::White
$list.AutoGenerateColumns = $false
$list.AllowUserToAddRows = $false
$list.AllowUserToDeleteRows = $false
$list.AllowUserToResizeRows = $false
$list.RowHeadersVisible = $false
$list.ScrollBars = 'Vertical'
$list.SelectionMode = 'FullRowSelect'
$list.MultiSelect = $false
$check = [Windows.Forms.DataGridViewCheckBoxColumn]::new()
$check.HeaderText = 'On'; $check.Width = 52
$name = [Windows.Forms.DataGridViewTextBoxColumn]::new()
$name.HeaderText = 'Mod'; $name.AutoSizeMode = 'Fill'; $name.ReadOnly = $true
$type = [Windows.Forms.DataGridViewTextBoxColumn]::new()
$type.HeaderText = 'Type'; $type.Width = 148; $type.ReadOnly = $true
$list.Columns.AddRange([Windows.Forms.DataGridViewColumn[]]@($check,$name,$type))
$list.add_CurrentCellDirtyStateChanged({ if ($list.IsCurrentCellDirty) { $list.CommitEdit([Windows.Forms.DataGridViewDataErrorContexts]::Commit) | Out-Null } })
$split = [Windows.Forms.SplitContainer]::new()
$split.Dock = 'Fill'
$split.Panel1.Controls.Add($list)
$split.Panel2Collapsed = $true
$layout.Controls.Add($split,0,2)

$settingsPanel = [Windows.Forms.TableLayoutPanel]::new()
$settingsPanel.Dock = 'Fill'
$settingsPanel.Padding = [Windows.Forms.Padding]::new(10,0,0,0)
$settingsPanel.ColumnCount = 1
$settingsPanel.RowCount = 5
$settingsPanel.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',32)) | Out-Null
$settingsPanel.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',34)) | Out-Null
$settingsPanel.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',34)) | Out-Null
$settingsPanel.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent',100)) | Out-Null
$settingsPanel.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',43)) | Out-Null
$split.Panel2.Controls.Add($settingsPanel)
$settingsTitle = [Windows.Forms.Label]::new()
$settingsTitle.Text = 'Mod settings'
$settingsTitle.Dock = 'Fill'
$settingsTitle.Font = [Drawing.Font]::new('Segoe UI',12,[Drawing.FontStyle]::Bold)
$settingsPanel.Controls.Add($settingsTitle,0,0)
$profilePicker=[Windows.Forms.ComboBox]::new()
$profilePicker.DropDownStyle='DropDownList'
$profilePicker.Dock='Fill'
$settingsPanel.Controls.Add($profilePicker,0,1)
$settingsGrid = [Windows.Forms.DataGridView]::new()
$settingsGrid.Dock = 'Fill'
$settingsGrid.BackgroundColor = [Drawing.Color]::White
$settingsGrid.AllowUserToAddRows = $false
$settingsGrid.AllowUserToDeleteRows = $false
$settingsGrid.RowHeadersVisible = $false
$settingsGrid.add_CurrentCellDirtyStateChanged({
    if ($settingsGrid.IsCurrentCellDirty) { $settingsGrid.CommitEdit([Windows.Forms.DataGridViewDataErrorContexts]::Commit) | Out-Null }
})
$optionName = [Windows.Forms.DataGridViewTextBoxColumn]::new()
$optionName.HeaderText='Setting'; $optionName.AutoSizeMode='Fill'; $optionName.ReadOnly=$true
$optionValue = [Windows.Forms.DataGridViewTextBoxColumn]::new()
$optionValue.HeaderText='Value'; $optionValue.Width=130
$settingsGrid.Columns.AddRange([Windows.Forms.DataGridViewColumn[]]@($optionName,$optionValue))
$filterPanel=[Windows.Forms.FlowLayoutPanel]::new()
$filterPanel.Dock='Fill'
$filterLabel=[Windows.Forms.Label]::new()
$filterLabel.Text='Find setting'
$filterLabel.TextAlign='MiddleLeft'
$filterLabel.Size=[Drawing.Size]::new(92,26)
$settingsFilter=[Windows.Forms.TextBox]::new()
$settingsFilter.Width=235
$filterPanel.Controls.AddRange([Windows.Forms.Control[]]@($filterLabel,$settingsFilter))
$settingsFilter.Add_TextChanged({
    $settingsGrid.EndEdit() | Out-Null
    $settingsGrid.CurrentCell=$null
    $query=$settingsFilter.Text.Trim()
    foreach ($row in $settingsGrid.Rows) {
        $row.Visible=(!$query -or $row.Tag.Name.IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or
            $row.Tag.Key.IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0)
    }
})
$settingsPanel.Controls.Add($filterPanel,0,2)
$settingsPanel.Controls.Add($settingsGrid,0,3)
$saveSettings = New-Button 'Save settings' 145
$saveSettings.Anchor = 'Left'
$settingsPanel.Controls.Add($saveSettings,0,4)
$script:modSelection=$null
$script:settingsSession=$null
$script:profileBusy=$false

function Read-SettingCell($Row) {
    $value=$Row.Cells[1].Value
    switch ($Row.Tag.Kind) {
        'bool' { if ($value) { 'true' } else { 'false' } }
        'flag' { if ($value) { '1' } else { '0' } }
        default { [string]$value }
    }
}
function Get-PendingSettings {
    $settingsGrid.EndEdit() | Out-Null
    foreach ($row in $settingsGrid.Rows) {
        $value=Read-SettingCell $row
        if ($value -cne $row.Tag.Value) { [pscustomobject]@{Field=$row.Tag;Value=$value} }
    }
}
function Confirm-SettingsDiscard {
    if (@(Get-PendingSettings).Count -eq 0) { return $true }
    [Windows.Forms.MessageBox]::Show($form,'Discard unsaved settings edits?','Red River Mod Controller','YesNo','Question') -eq 'Yes'
}
function Load-SettingsProfile([int]$Index) {
    $script:settingsSession=$null
    $settingsGrid.Rows.Clear()
    $settingsFilter.Clear()
    $saveSettings.Enabled=$false
    $entry=$script:modSelection
    $profile=$script:Profiles[$entry.Name][$Index]
    $target=Join-Path $entry.Path $profile.File
    $exists=[IO.File]::Exists($target)
    if (!$exists -and !$profile.ContainsKey('Initial')) { throw "Settings file unavailable: $($profile.File)" }
    $content=if ($exists) { [IO.File]::ReadAllText($target) } else { $profile.Initial }
    $fields=@(Get-ModFields $entry.Name $profile $content)
    if (!$fields.Count) { throw 'No editable settings were found in this version.' }
    foreach ($field in $fields) {
        $row=$settingsGrid.Rows[$settingsGrid.Rows.Add()]
        $row.Tag=$field
        $row.Cells[0].Value=$field.Name
        $row.Cells[0].ToolTipText=$field.Key
        if ($field.Kind -in @('bool','flag')) {
            $row.Cells[1]=[Windows.Forms.DataGridViewCheckBoxCell]::new()
            if ($field.Value -in @('true','1')) { $row.Cells[1].Value=$true } else { $row.Cells[1].Value=$false }
        } elseif ($field.Choices -and $field.Value -cin $field.Choices) {
            $cell=[Windows.Forms.DataGridViewComboBoxCell]::new()
            $cell.Items.AddRange([object[]]$field.Choices)
            $row.Cells[1]=$cell
            $row.Cells[1].Value=$field.Value
        } else { $row.Cells[1].Value=$field.Value }
    }
    $script:settingsSession=[pscustomobject]@{Path=$target;Source=$content;Exists=$exists;Index=$Index}
    $saveSettings.Enabled=$true
}
function Open-ModSettings($Entry) {
    $script:modSelection=$Entry
    $script:settingsSession=$null
    $settingsGrid.Rows.Clear()
    $profilePicker.Items.Clear()
    $saveSettings.Enabled=$false
    $settingsTitle.Text=$Entry.Name+' settings'
    $split.Panel2Collapsed=$false
    $split.SplitterDistance=[Math]::Max(150,[int]($split.Width*0.51))
    $profiles=$script:Profiles[$Entry.Name]
    $profilePicker.Visible=$null -ne $profiles
    $filterPanel.Visible=$null -ne $profiles
    if (!$profiles) {
        $settingsTitle.Text=$Entry.Name+' - no editable settings found'
        return
    }
    $script:profileBusy=$true
    try {
        foreach ($profile in $profiles) { [void]$profilePicker.Items.Add($profile.Label) }
        $profilePicker.SelectedIndex=0
    } finally { $script:profileBusy=$false }
    Load-SettingsProfile 0
}
$profilePicker.Add_SelectedIndexChanged({
    if ($script:profileBusy -or $profilePicker.SelectedIndex -lt 0) { return }
    if (!(Confirm-SettingsDiscard)) {
        $script:profileBusy=$true
        try { $profilePicker.SelectedIndex=$script:settingsSession.Index } finally { $script:profileBusy=$false }
        return
    }
    try { Load-SettingsProfile $profilePicker.SelectedIndex } catch { Show-Error $_.Exception.Message }
})
$list.Add_CellClick({
    param($sender,$event)
    if ($event.RowIndex -lt 0 -or $event.ColumnIndex -eq 0) { return }
    $entry=$list.Rows[$event.RowIndex].Tag
    if ($entry.Type -ne 'UE4SS' -or (!$split.Panel2Collapsed -and $script:modSelection.Path -eq $entry.Path)) { return }
    if (!(Confirm-SettingsDiscard)) { return }
    try { Open-ModSettings $entry } catch { Show-Error $_.Exception.Message }
})
$actions = [Windows.Forms.FlowLayoutPanel]::new()
$actions.Dock = 'Fill'
$actions.WrapContents = $false
$layout.Controls.Add($actions,0,3)
$all = New-Button 'Enable all' 92
$none = New-Button 'Disable all' 92
$only = New-Button 'Test selected only' 146
$restore = New-Button 'Restore previous' 145
$apply = New-Button 'Apply changes' 130
$apply.BackColor = [Drawing.Color]::FromArgb(218,239,224)
$actions.Controls.AddRange([Windows.Forms.Control[]]@($all,$none,$only,$restore,$apply))
$status = [Windows.Forms.Label]::new()
$status.Dock = 'Fill'
$status.AutoEllipsis = $true
$status.ForeColor = $theme.Muted
$layout.Controls.Add($status,0,5)

$launchRow=[Windows.Forms.FlowLayoutPanel]::new()
$launchRow.Dock='Fill'
$launchRow.WrapContents=$false
$layout.Controls.Add($launchRow,0,4)
$launchModded=New-Button 'Launch with mods' 149
$launchVanilla=New-Button 'Launch without mods' 163
$profileNames=[Windows.Forms.ComboBox]::new()
$profileNames.Width=153
$profileNames.DropDownStyle='DropDownList'
$saveProfile=New-Button 'Save profile' 96
$loadProfile=New-Button 'Load profile' 96
$launchRow.Controls.AddRange([Windows.Forms.Control[]]@($launchModded,$launchVanilla,$profileNames,$saveProfile,$loadProfile))
$profileNames.Add_SelectedIndexChanged({ $loadProfile.Enabled=$profileNames.SelectedIndex -gt 0 })
$watch=[Windows.Forms.Timer]::new()
$watch.Interval=1500
$script:vanillaWait=$null

function Update-ProfileList {
    $previousName=$profileNames.SelectedItem
    $profileNames.Items.Clear()
    [void]$profileNames.Items.Add('Saved profiles')
    foreach ($profile in ($state.Profiles | Where-Object Game -eq $script:loadedGame | Sort-Object Name)) {
        [void]$profileNames.Items.Add([string]$profile.Name)
    }
    if ($previousName -and $profileNames.Items.Contains($previousName)) { $profileNames.SelectedItem=$previousName }
    else { $profileNames.SelectedIndex=0 }
}

function Get-GridSelection {
    $list.EndEdit() | Out-Null
    foreach ($row in $list.Rows) { [pscustomobject]@{Path=$row.Tag.Path;Enabled=[bool]$row.Cells[0].Value} }
}
function Assert-LaunchFolder {
    if (!$script:loadedGame -or [IO.Path]::GetFullPath($pathBox.Text.Trim()) -ne $script:loadedGame) {
        throw 'Reload the list for this game folder first.'
    }
    if (Test-IRRRunning) { throw 'Incursion: Red River is already running.' }
    if ([IO.File]::Exists($vanillaJournal)) { throw 'Wait for the no-mods launch to finish restoring your mod selection.' }
}
function Set-LaunchLock([bool]$Locked) {
    foreach ($control in @($location,$list,$actions,$settingsPanel,$launchModded,$profileNames,$saveProfile)) {
        $control.Enabled=!$Locked
    }
    $loadProfile.Enabled=!$Locked -and $profileNames.SelectedIndex -gt 0
    $launchVanilla.Text=if ($Locked) { 'Restore mods' } else { 'Launch without mods' }
}
function Finish-VanillaLaunch {
    Restore-VanillaSelection $vanillaJournal
    $watch.Stop()
    $script:vanillaWait=$null
    Set-LaunchLock $false
    Update-View
    $status.Text='Previous mod selection restored.'
}
$watch.Add_Tick({
    try {
        if (Test-IRRRunning) {
            if (!$script:vanillaWait.ObservedGame) {
                $script:vanillaWait.ObservedGame=$true
                Write-ManagerJson $vanillaJournal $script:vanillaWait
            }
            $status.Text='Playing without managed mods. Your selection will return when the game closes.'
        } elseif ($script:vanillaWait.ObservedGame -or
                  [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()-[long]$script:vanillaWait.Started -ge 180) {
            Finish-VanillaLaunch
        }
    } catch {
        $watch.Stop()
        Set-LaunchLock $true
        $status.Text='Could not restore mods. Close the game and use Restore mods to retry.'
        Show-Error $_.Exception.Message
    }
})
$launchModded.Add_Click({
    try {
        Assert-LaunchFolder
        if (@(Get-PendingSettings).Count) { throw 'Save the open settings panel before launching.' }
        $uri=Get-IRRLaunchUri $script:loadedGame
        $savedGame=Invoke-PrelaunchBackup
        $launchGame=$script:loadedGame
        $launchSelection=@(Get-GridSelection)
        $apply.PerformClick()
        $actual=@(Get-ModEntries $launchGame)
        $pending=@(Get-SelectionChanges $actual $launchSelection)
        if ($pending.Count) { throw 'The selected mods were not applied. Check Apply changes before launching.' }
        Start-Process $uri
        $status.Text=if ($savedGame) { 'Save backup created. Opening the game through Steam.' } else { 'Opening Incursion: Red River through Steam.' }
    } catch { Show-Error $_.Exception.Message }
})
$launchVanilla.Add_Click({
    if ([IO.File]::Exists($vanillaJournal)) {
        try {
            if (Test-IRRRunning) { throw 'Close Incursion: Red River before restoring mods.' }
            $choice=[Windows.Forms.MessageBox]::Show($form,'If Steam is still preparing to launch, cancel that launch first. Restore your mod selection now?','Red River Mod Controller','YesNo','Question')
            if ($choice -eq 'Yes') { Finish-VanillaLaunch }
        } catch { Show-Error $_.Exception.Message }
        return
    }
    try {
        Assert-LaunchFolder
        if (@(Get-PendingSettings).Count) { throw 'Save the open settings panel before launching.' }
        $uri=Get-IRRLaunchUri $script:loadedGame
        $savedGame=Invoke-PrelaunchBackup
        try {
            $script:vanillaWait=Start-VanillaSelection $script:loadedGame $vanillaJournal
            Set-LaunchLock $true
            $status.Text=if ($savedGame) { 'Save backup created. Waiting for Steam.' } else { 'Waiting for Steam. If the launch was canceled, click Restore mods.' }
            Start-Process $uri
            $watch.Start()
        } catch {
            if ([IO.File]::Exists($vanillaJournal) -and !(Test-IRRRunning)) { Finish-VanillaLaunch }
            throw
        }
    } catch { Show-Error $_.Exception.Message }
})
$saveProfile.Add_Click({
    if (!$script:loadedGame) { return }
    $dialog=[Windows.Forms.Form]::new()
    $dialog.Text='Save mod profile'
    $dialog.StartPosition='CenterParent'
    $dialog.FormBorderStyle='FixedDialog'
    $dialog.ClientSize=[Drawing.Size]::new(360,90)
    $input=[Windows.Forms.TextBox]::new()
    $input.Location=[Drawing.Point]::new(12,12)
    $input.Width=336
    if ($profileNames.SelectedIndex -gt 0) { $input.Text=[string]$profileNames.SelectedItem }
    $okay=New-Button 'Save' 86
    $okay.Location=[Drawing.Point]::new(262,48)
    $okay.DialogResult='OK'
    $dialog.Controls.AddRange([Windows.Forms.Control[]]@($input,$okay))
    $dialog.AcceptButton=$okay
    Set-DarkTheme $dialog
    try {
        if ($dialog.ShowDialog($form) -ne 'OK') { return }
        $name=$input.Text.Trim()
        if (!$name -or $name.Length -gt 60 -or $name -eq 'Saved profiles') { throw 'Enter a distinct profile name between 1 and 60 characters.' }
        $other=@($state.Profiles | Where-Object { $_.Game -ne $script:loadedGame -or $_.Name -ine $name })
        $game=$script:loadedGame
        $profile=[pscustomobject]@{Name=$name;Game=$game;Selection=@(Get-GridSelection)}
        $nextState=$state.Clone()
        $nextState.Profiles=$other+@($profile)
        Write-ManagerJson $stateFile $nextState
        $state.Profiles=$nextState.Profiles
        Update-ProfileList
        $profileNames.SelectedItem=$name
        $status.Text="Saved $name. A profile stores which mods are checked."
    } catch { Show-Error $_.Exception.Message } finally { $dialog.Dispose() }
})
$loadProfile.Add_Click({
    if ($profileNames.SelectedIndex -lt 1) { return }
    $name=[string]$profileNames.SelectedItem
    $profile=$state.Profiles | Where-Object { $_.Name -ieq $name -and $_.Game -eq $script:loadedGame } | Select-Object -First 1
    if (!$profile) { return }
    $selection=@{}
    foreach ($item in $profile.Selection) { $selection[$item.Path]=[bool]$item.Enabled }
    foreach ($row in $list.Rows) {
        if ($selection[$row.Tag.Path]) { $row.Cells[0].Value=$true } else { $row.Cells[0].Value=$false }
    }
    $status.Text="Loaded $name. Click Apply changes or Launch with mods."
})
function Invoke-PrelaunchBackup {
    if (!$state.BackupOnLaunch) { return }
    $locations=Get-IRRSaveLocation
    New-IRRSaveBackup $locations.SaveRoot $locations.BackupRoot 'launch'
}

function Update-BackupsList {
    $ui=$script:backupUI
    $ui.List.Items.Clear()
    foreach ($backup in Get-IRRSaveBackups $ui.Paths.BackupRoot) { [void]$ui.List.Items.Add($backup) }
    if ($ui.List.Items.Count) { $ui.List.SelectedIndex=0 }
}
function Show-BackupWindow {
    $dialog=[Windows.Forms.Form]::new()
    $dialog.Text='IRR save backups'
    $dialog.StartPosition='CenterParent'
    $dialog.ClientSize=[Drawing.Size]::new(660,420)
    $dialog.MinimumSize=[Drawing.Size]::new(630,350)
    $dialog.Font=$form.Font
    $layoutBackup=[Windows.Forms.TableLayoutPanel]::new()
    $layoutBackup.Dock='Fill'
    $layoutBackup.Padding=[Windows.Forms.Padding]::new(14)
    $layoutBackup.ColumnCount=1
    $layoutBackup.RowCount=5
    foreach ($height in @(28,30,0,42,42)) {
        $row=if ($height) { [Windows.Forms.RowStyle]::new('Absolute',$height) } else { [Windows.Forms.RowStyle]::new('Percent',100) }
        [void]$layoutBackup.RowStyles.Add($row)
    }
    $dialog.Controls.Add($layoutBackup)
    $label=[Windows.Forms.Label]::new()
    $label.Dock='Fill'
    $label.Text='Backups of Test_C / Saved / SaveGames'
    $layoutBackup.Controls.Add($label,0,0)
    $auto=[Windows.Forms.CheckBox]::new()
    $auto.Dock='Fill'
    $auto.Text='Back up saves before launching from this manager'
    $auto.Checked=[bool]$state.BackupOnLaunch
    $layoutBackup.Controls.Add($auto,0,1)
    $saved=[Windows.Forms.ListBox]::new()
    $saved.Dock='Fill'
    $saved.DisplayMember='Name'
    $settingsRow=[Windows.Forms.FlowLayoutPanel]::new()
    $settingsRow.Dock='Fill'
    $backupNow=New-Button 'Back up now' 109
    $restoreBackup=New-Button 'Restore selected' 139
    $openFolder=New-Button 'Open backup folder' 151
    $closeBackup=New-Button 'Close' 75
    $closeBackup.DialogResult='Cancel'
    $dialog.CancelButton=$closeBackup
    $settingsRow.Controls.AddRange([Windows.Forms.Control[]]@($backupNow,$restoreBackup,$openFolder,$closeBackup))
    $layoutBackup.Controls.Add($saved,0,2)
    $layoutBackup.Controls.Add($settingsRow,0,3)
    $backupMessage=[Windows.Forms.Label]::new()
    $backupMessage.Dock='Fill'
    $backupMessage.Text='Close the game before making or restoring a backup.'
    $layoutBackup.Controls.Add($backupMessage,0,4)
    $script:backupUI=@{Dialog=$dialog;Paths=(Get-IRRSaveLocation);List=$saved;Message=$backupMessage;Updating=$false}

    $auto.Add_CheckedChanged({
        $ui=$script:backupUI
        if ($ui.Updating) { return }
        $old=$state.BackupOnLaunch
        $state.BackupOnLaunch=$this.Checked
        try { Save-State; $ui.Message.Text='Launch backup preference saved.' }
        catch {
            $state.BackupOnLaunch=$old
            $ui.Updating=$true
            try { $this.Checked=$old } finally { $ui.Updating=$false }
            $ui.Message.Text=$_.Exception.Message
        }
    })
    $backupNow.Add_Click({
        $ui=$script:backupUI
        try {
            $result=New-IRRSaveBackup $ui.Paths.SaveRoot $ui.Paths.BackupRoot
            if (!$result) { $ui.Message.Text='No SaveGames folder found for this Windows user.'; return }
            Update-BackupsList
            $ui.Message.Text='Backup saved.'
        } catch { $ui.Message.Text=$_.Exception.Message }
    })
    $restoreBackup.Add_Click({
        $ui=$script:backupUI
        $selected=$ui.List.SelectedItem
        if (!$selected) { $ui.Message.Text='Select a backup first.'; return }
        if (Test-IRRRunning) { $ui.Message.Text='Close Incursion: Red River before restoring saves.'; return }
        $answer=[Windows.Forms.MessageBox]::Show($ui.Dialog,"Restore $($selected.Name)? The current saves will be moved to a before-restore backup.",'Restore game saves','YesNo','Warning')
        if ($answer -ne 'Yes') { return }
        try {
            $previous=Restore-IRRSaveBackup $ui.Paths.SaveRoot $ui.Paths.BackupRoot $selected.FullName
            Update-BackupsList
            $ui.Message.Text=if ($previous) { 'Saves restored. Your previous saves are in a before-restore backup.' } else { 'Saves restored.' }
        } catch { $ui.Message.Text=$_.Exception.Message }
    })
    $openFolder.Add_Click({
        $ui=$script:backupUI
        try {
            [void][IO.Directory]::CreateDirectory($ui.Paths.BackupRoot)
            Start-Process -FilePath $ui.Paths.BackupRoot
        } catch { $ui.Message.Text=$_.Exception.Message }
    })
    try {
        Set-DarkTheme $dialog
        $backupMessage.ForeColor=$theme.Muted
        Update-BackupsList
        [void]$dialog.ShowDialog($form)
    } finally { $script:backupUI=$null; $dialog.Dispose() }
}
$backupButton.Add_Click({ Show-BackupWindow })
function Show-Error([string]$Message) {
    [Windows.Forms.MessageBox]::Show($form,$Message,'Red River Mod Controller','OK','Warning') | Out-Null
}
$saveSettings.Add_Click({
    try {
        if (Get-Process -Name 'Test_C*' -ErrorAction SilentlyContinue) { throw 'Close Incursion: Red River before saving settings.' }
        $changes=@(Get-PendingSettings)
        if (!$changes.Count) { $status.Text='No settings changed.'; return }
        $saved=Save-ModFields $script:settingsSession $changes
        if ($saved) {
            Load-SettingsProfile $script:settingsSession.Index
            $status.Text='Settings saved. They take effect on the next launch.'
        }
    } catch { Show-Error $_.Exception.Message }
})
function Update-View([object[]]$Items) {
    $script:settingsSession=$null
    $settingsGrid.Rows.Clear()
    $split.Panel2Collapsed = $true
    $list.Rows.Clear()
    $script:loadedGame = $null
    $restore.Enabled = $false
    $game = Resolve-IRRGameFolder $pathBox.Text
    if (!$PSBoundParameters.ContainsKey('Items')) { $Items=@(Get-ModEntries $game | Sort-Object Name,Type) }
    foreach ($entry in $items) {
                $i = $list.Rows.Add([object[]]@($false,$entry.Name,$entry.Type))
        if ($entry.Enabled) { $list.Rows[$i].Cells[0].Value = $true }
        $list.Rows[$i].Tag = $entry
    }
    $script:loadedGame = $game
    $pathBox.Text=$game
    Update-ProfileList
    $restore.Enabled = $items.Count -gt 0
        $enabledScripts = @($items | Where-Object { $_.Enabled -and $_.Type -eq 'UE4SS' }).Count
    $enabledPackages = @($items | Where-Object { $_.Enabled -and $_.Type -eq 'Game package' }).Count
    $notice=Get-ExternalLoaderNotice $game
    $status.Text = if ($notice) { $notice } else { "$enabledScripts scripts and $enabledPackages packages enabled. Close the game before applying." }
}
function Watch-ModFiles {
    if (!$script:loadedGame -or $form.WindowState -eq 'Minimized' -or
        [IO.File]::Exists($vanillaJournal) -or $script:backupUI -or
        $list.IsCurrentCellInEditMode -or $settingsGrid.IsCurrentCellInEditMode -or $list.IsCurrentCellDirty) { return }
    if ($pathBox.Text -ne $script:loadedGame) { return }
    try {
        $entries=@(Get-ModEntries $script:loadedGame | Sort-Object Name,Type)
        $original=@(foreach ($row in $list.Rows) { $row.Tag })
        $listChanged=(Get-EntrySignature $entries) -cne (Get-EntrySignature $original)
        $settingsChanged=Test-SettingsChanged $script:settingsSession
        if (!$listChanged -and !$settingsChanged) {
            if ($script:watchNotice -and $status.Text -eq $script:watchNotice) { $status.Text='Installed mods are up to date.' }
            $script:watchNotice=$null
            return
        }
        $modEdits=$false
        if ($listChanged) {
            foreach ($row in $list.Rows) {
                if ([bool]$row.Cells[0].Value -ne [bool]$row.Tag.Enabled) { $modEdits=$true; break }
            }
        }
        if ($modEdits -or @(Get-PendingSettings).Count) {
            $script:watchNotice='Files changed on disk. Automatic refresh is waiting for your pending edits.'
            $status.Text=$script:watchNotice
            return
        }
        $profileIndex=$profilePicker.SelectedIndex
        if ($listChanged) {
            $openPath=if (!$split.Panel2Collapsed -and $script:modSelection) { $script:modSelection.Path }
            $selectedPath=if ($list.SelectedRows.Count) { $list.SelectedRows[0].Tag.Path }
            Update-View -Items $entries
            if ($selectedPath) {
                foreach ($row in $list.Rows) {
                    if ($row.Tag.Path -eq $selectedPath) {
                        $list.CurrentCell=$row.Cells[1]
                        $row.Selected=$true
                        break
                    }
                }
            }
            if ($openPath) {
                $reopen=$entries | Where-Object Path -eq $openPath | Select-Object -First 1
                if ($reopen) { Open-ModSettings $reopen }
            }
        }
        if ($profileIndex -ge 0 -and !$split.Panel2Collapsed -and $profileIndex -lt $profilePicker.Items.Count) {
            if ($profilePicker.SelectedIndex -ne $profileIndex) { $profilePicker.SelectedIndex=$profileIndex }
            elseif ($settingsChanged -and !$listChanged) { Load-SettingsProfile $profileIndex }
        }
        $script:watchNotice=$null
        $status.Text='Refreshed changes from disk.'
    } catch {
        $script:watchNotice='Refresh pending. '+$_.Exception.Message
        $status.Text=$script:watchNotice
    }
}
$diskWatch=[Windows.Forms.Timer]::new()
$diskWatch.Interval=3500
$diskWatch.Add_Tick({ Watch-ModFiles })
$form.Add_Activated({ Watch-ModFiles })
function Connect-Game([string]$Path) {
    $pathBox.Text=Resolve-IRRGameFolder $Path
    Update-View
    if ($state.Game -ne $script:loadedGame) {
        $state.Game=$script:loadedGame
        Save-State
    }
}
$findGame.Add_Click({
    if (!(Confirm-SettingsDiscard)) { return }
    try {
        $detected=Find-IRRSteamGame
        if (!$detected) { throw 'Steam did not report a game folder. Use Browse to select the game folder or Test_C.' }
        Connect-Game $detected
    } catch { Show-Error $_.Exception.Message }
})
$browse.Add_Click({
    $dialog = [Windows.Forms.FolderBrowserDialog]::new()
    $dialog.Description = 'Select the Incursion Red River game folder or Test_C'
    if (Test-Path -LiteralPath $pathBox.Text) { $dialog.SelectedPath = $pathBox.Text }
    if ($dialog.ShowDialog($form) -eq 'OK' -and (Confirm-SettingsDiscard)) {
        try { Connect-Game $dialog.SelectedPath } catch { Show-Error $_.Exception.Message }
    }
    $dialog.Dispose()
})
$refresh.Add_Click({ if (!(Confirm-SettingsDiscard)) { return }; try { Update-View } catch { Show-Error $_.Exception.Message } })
function Set-AllCheckboxes([bool]$Enabled) {
    foreach ($row in $list.Rows) {
        if ($Enabled) { $row.Cells[0].Value=$true } else { $row.Cells[0].Value=$false }
    }
    $status.Text = if ($Enabled) { 'All entries checked. Click Apply changes.' } else { 'All entries unchecked. Click Apply changes.' }
}
function Set-OnlyGroup([string]$Group) {
    foreach ($row in $list.Rows) {
        if ($row.Tag.Group -eq $Group) { $row.Cells[0].Value=$true } else { $row.Cells[0].Value=$false }
    }
    $status.Text = "Only $Group checked. Click Apply changes."
}
function Restore-Selection {
    $previous = @{}
    if ($state.PreviousGame -eq $script:loadedGame) {
        foreach ($entry in $state.Previous) { $previous[$entry.Path] = [bool]$entry.Enabled }
    }
    if ($previous.Count -eq 0) {
        $pending = @($list.Rows | Where-Object { [bool]$_.Cells[0].Value -ne [bool]$_.Tag.Enabled }).Count
        if (!$pending) {
            $status.Text='No previous selection yet. It is saved when you first apply changes.'
            return
        }
        foreach ($row in $list.Rows) {
            if ($row.Tag.Enabled) { $row.Cells[0].Value=$true } else { $row.Cells[0].Value=$false }
        }
        $status.Text='Pending edits cleared. Installed mods are unchanged.'
        return
    }
    $planned = 0
    foreach ($row in $list.Rows) {
        if (!$previous.ContainsKey($row.Tag.Path)) { continue }
        if ($previous[$row.Tag.Path]) { $row.Cells[0].Value=$true } else { $row.Cells[0].Value=$false }
        if ([bool]$row.Cells[0].Value -ne [bool]$row.Tag.Enabled) { $planned++ }
    }
    $status.Text = if ($planned) {
        "Previous selection loaded. Click Apply changes to switch $planned entries."
    } else {
        'The installed selection already matches the previous one.'
    }
}
$all.Add_Click({ Set-AllCheckboxes $true })
$none.Add_Click({ Set-AllCheckboxes $false })
$only.Add_Click({
    if ($list.SelectedRows.Count -eq 0) { $status.Text='Select a mod row first.'; return }
    Set-OnlyGroup $list.SelectedRows[0].Tag.Group
})
$restore.Add_Click({ Restore-Selection })
$apply.Add_Click({
    try {
        if (!$script:loadedGame -or [IO.Path]::GetFullPath($pathBox.Text.Trim()) -ne $script:loadedGame) { throw 'Reload the list for this game folder before applying.' }
        if (Test-IRRRunning) { throw 'Close Incursion: Red River before applying changes.' }
        if ([IO.File]::Exists($vanillaJournal)) { throw 'Finish restoring the no-mods launch before applying other changes.' }
        $list.EndEdit() | Out-Null
        $changes = @(foreach ($row in $list.Rows) {
            $wanted = [bool]$row.Cells[0].Value
            if ($wanted -ne $row.Tag.Enabled) { [pscustomobject]@{Entry=$row.Tag; Enabled=$wanted} }
        })
        if (!$changes.Count) { $status.Text='No changes to apply.'; return }
        $previous = @(foreach ($row in $list.Rows) { @{Path=$row.Tag.Path; Enabled=$row.Tag.Enabled} })
        if (!(Confirm-SettingsDiscard)) { return }
        $count = Set-ModEntries $changes
        $state.Game=$script:loadedGame
        $state.PreviousGame=$script:loadedGame
        $state.Previous=$previous
        try { Save-State } catch { Show-Error 'The mods were updated, but the previous selection could not be saved.' }
        Update-View
        $status.Text = "$count changes applied. Previous selection saved. You can launch the game."
    } catch { Show-Error $_.Exception.Message }
})
Set-DarkTheme $form
$status.ForeColor=$theme.Muted
try {
    try { $pathBox.Text=Resolve-IRRGameFolder $state.Game }
    catch { $pathBox.Text=Find-IRRSteamGame }
    if ($pathBox.Text) { Update-View }
    else { $status.Text='Select Find game or Browse. Mods will appear as soon as a folder is selected.' }
} catch { $status.Text=$_.Exception.Message }
if ($SmokeTest) {
    if ($form.BackColor -ne $theme.Window -or $list.DefaultCellStyle.ForeColor -ne $theme.Text) { throw 'Dark theme did not apply.' }
    function Assert-VisualCount([int]$Expected) {
        $count=@($list.Rows | Where-Object { $_.Cells[0].FormattedValue -eq $true }).Count
        if ($count -ne $Expected) { throw "Expected $Expected checked entries, saw $count." }
    }
    if ($list.Rows.Count -lt 1) { throw 'No installed mods loaded in the window.' }
    $installed = @($list.Rows | Where-Object { $_.Tag.Enabled }).Count
    Assert-VisualCount $installed
    Set-AllCheckboxes $false
    Assert-VisualCount 0
    Set-AllCheckboxes $true
    Assert-VisualCount $list.Rows.Count
    Set-OnlyGroup 'RaidSkills'
    Assert-VisualCount @($list.Rows | Where-Object { $_.Tag.Group -eq 'RaidSkills' }).Count
    $state.PreviousGame=$script:loadedGame
    $state.Previous=@(foreach ($row in $list.Rows) { @{Path=$row.Tag.Path;Enabled=$row.Tag.Group -eq 'IRRLooted'} })
    Restore-Selection
    Assert-VisualCount 1
    Update-View
    Assert-VisualCount $installed
    foreach ($row in $list.Rows) {
        $entry=$row.Tag
        if ($entry.Type -ne 'UE4SS' -or !$script:Profiles[$entry.Name]) { continue }
        Open-ModSettings $entry
        for ($profileIndex=0; $profileIndex -lt $script:Profiles[$entry.Name].Count; $profileIndex++) {
            Load-SettingsProfile $profileIndex
            foreach ($fieldRow in $settingsGrid.Rows) {
                if ($fieldRow.Tag.Kind -in @('bool','flag') -and $fieldRow.Cells[1].FormattedValue -ne ($fieldRow.Tag.Value -in @('true','1'))) {
                    throw "Checkbox differs from file: $($entry.Name) / $($fieldRow.Tag.Key)"
                }
            }
            if (@(Get-PendingSettings).Count) { throw "Opening $($entry.Name) marked settings as changed." }
            Write-Output "$($entry.Name) / $($script:Profiles[$entry.Name][$profileIndex].Label): $($settingsGrid.Rows.Count) settings."
        }
    }
    if ($RefreshTestFolder) {
        $pathBox.Text=$RefreshTestFolder
        Update-View
        $entry=$list.Rows[0].Tag
        Open-ModSettings $entry
        $cfg=$script:settingsSession.Path
        [IO.File]::WriteAllText($cfg,"radar.RANGE_M=150`n")
        Watch-ModFiles
        if ($settingsGrid.Rows[0].Tag.Value -ne '150') { throw 'Automatic settings reload failed.' }
        $list.Rows[0].Cells[0].Value=$false
        $new=Join-Path $RefreshTestFolder 'Binaries/Win64/ue4ss/Mods/NewMod/Scripts'
        [void][IO.Directory]::CreateDirectory($new)
        [IO.File]::WriteAllText((Join-Path $new 'main.lua'),'-- test')
        Watch-ModFiles
        if ($list.Rows.Count -ne 1 -or $list.Rows[0].Cells[0].Value -ne $false -or $status.Text -notmatch 'pending edits') {
            throw 'Automatic refresh did not preserve the edited checkbox.'
        }
        $list.Rows[0].Cells[0].Value=$true
        Watch-ModFiles
        if ($list.Rows.Count -ne 2 -or $split.Panel2Collapsed) { throw 'Automatic list refresh did not preserve the open panel.' }
        $settingsGrid.Rows[0].Cells[1].Value='200'
        [IO.File]::WriteAllText($cfg,"radar.RANGE_M=225`n")
        Watch-ModFiles
        if ($settingsGrid.Rows[0].Cells[1].Value -ne '200') { throw 'Automatic refresh overwrote a settings edit.' }
        Write-Output 'Automatic refresh and edit preservation passed.'
    }
    Write-Output "Verified Reload, Enable all, Disable all, Test selected only, and Restore previous. $installed entries enabled on disk."
    return
}
if ([IO.File]::Exists($vanillaJournal)) {
    try {
        $script:vanillaWait=[IO.File]::ReadAllText($vanillaJournal) | ConvertFrom-Json
        Set-LaunchLock $true
        $watch.Start()
        $status.Text='No-mods session recovered. If the game is closed, click Restore mods.'
    } catch { Show-Error $_.Exception.Message }
}
$form.Add_FormClosing({
    param($sender,$event)
    if ([IO.File]::Exists($vanillaJournal) -and $event.CloseReason -eq 'UserClosing') {
        $choice=[Windows.Forms.MessageBox]::Show($form,'Keep the manager open to restore mods when the game exits. Close anyway? You can restore them from this manager when you reopen it.','Red River Mod Controller','YesNo','Question')
        if ($choice -ne 'Yes') { $event.Cancel=$true }
    }
})
$mutex=[Threading.Mutex]::new($false,'Local\IRRModManager')
$ownsMutex=$false
try {
    try { $ownsMutex=$mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $ownsMutex=$true }
    if (!$ownsMutex) { Show-Error 'Red River Mod Controller is already open.'; return }
    $diskWatch.Start()
    [void]$form.ShowDialog()
} finally {
    $diskWatch.Dispose()
    if ($ownsMutex) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}