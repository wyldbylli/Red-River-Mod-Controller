Red River Mod Controller v1.4.2

1. Extract this ZIP to a writable folder.
2. Double-click Start-Red-River-Mod-Controller.cmd.
3. The manager checks your Steam libraries and lists installed mods.
   If the list is empty, click Find game or use the manual steps below.

Manual folder selection
In Steam Library, right-click Incursion: Red River, select Manage, then
Browse local files. In the manager click Browse and select the folder
Steam opened. Selecting its Test_C subfolder also works.
The list loads as soon as the folder is selected. It refreshes automatically when installed mods or open settings change on disk. Reload refreshes immediately. Automatic refresh waits while you have unsaved edits.

Close the game. Check or uncheck any row, then click Apply changes.
Enable all and Disable all change the checkboxes in one click.
For a one-mod test, select its row and click Test selected only, then
Apply changes. Restore previous loads the selection from before the last
Apply. Click Apply changes to put it back. Reload discards pending edits
and reads the files currently on disk.

UE4SS entries switch between enabled.txt and disabled.txt.
Game package entries rename recognized mod .pak files to .pak.disabled
and back. Script and package entries are listed separately. Only selected
mod checks both when their names match. Stock Windows game packages are
excluded. Unrecognized files and any custom external loader configurations
may require their own controls. The manager keeps files in place.

Mod settings

Click a mod's name, rather than its enable checkbox, to open its settings.
Use Find setting to narrow the list. BodyPanel has separate Saved settings
and Layout and timing menus. Click Save settings while the game is closed.
In-game settings backed by the same file appear here automatically once the file is saved and the settings panel has no pending edits.

Settings are available for Advanced Radar, BodyPanel, IRRLooted,
IRRBodyLocator, IRRStanceHUD, IRRPerformanceMonitor, IRRPersonality,
IRRRaidAIProbe, KeepStartingKitOnDeath, MagCheckFireMode,
PostRaidDamageLog, RaidSkills, SafehouseOverhaul, UnsafeSafes, and Wounder.
Packaged mods without editable files show no settings.
IRR Raid AI Config is adjusted in a live raid with Ctrl+Shift+G.

For existing files the manager keeps the last pre-edit copy as .manager.bak.
The editor changes values in existing config files or declared configuration
blocks. It does not run Lua, edit progression saves, or modify game packages.

Launch and profiles

Launch with mods applies checked entries and launches through Steam.
Launch without mods temporarily disables managed scripts and packages.
Leave the manager open to restore your selection when the game exits.
If Steam does not start the game, cancel the Steam launch if necessary,
then click Restore mods. You can also reopen the manager to recover.
An explicit UE4SS load list or additional configured mod folders block
this feature because this manager cannot safely disable those mods.
Independently installed
loaders or packages outside that list may need their own controls.

Save profile saves the current checkboxes under a name. Load profile
updates the checkboxes. Use Apply changes or Launch with mods to use it.
Profiles store enable selections. Per-mod settings are saved separately.
The .cmd launcher starts Windows PowerShell with an execution policy
override for that process only. It does not require administrator access
or change Windows execution policy settings.

Save backups

Open Save backups, then Back up now with the game closed. The manager
copies the Windows user's Test_C/Saved/SaveGames folder to LocalAppData
under IRRModManager/SaveBackups. This includes mod data inside SaveGames.
Mod data stored elsewhere and Steam Cloud history are outside this copy.

Check Back up saves before launching from this manager to take a snapshot
before either launch mode. It is off by default. A first launch with no
SaveGames folder can still proceed.

To restore, close the game, select a backup, click Restore selected,
and confirm. The previous active save folder is retained as a separate
before-restore backup.