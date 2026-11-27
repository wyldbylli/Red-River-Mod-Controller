# Red River Mod Controller

**Current release · v1.4.2**  
A Windows utility for managing installed mods for **Incursion: Red River**. Use it to switch mods on and off, isolate a mod for testing, edit supported settings, save profiles, and back up local game saves.

## Features

| Feature | What it does |
| --- | --- |
| **Find game** | Looks for Incursion: Red River in your Steam libraries and lists the mods it finds. |
| **Enable and disable mods** | Changes individual entries or the entire list. **Test selected only** selects one mod and any recognized package with a matching name. |
| **Profiles** | Saves named mod selections, such as a normal setup or a troubleshooting setup. |
| **Mod settings** | Opens an editor inside the manager for supported mods. It reads and writes the same files the mods use. |
| **Automatic refresh** | Picks up changes to the installed mod list, enabled states, and the settings file currently open in the manager. |
| **Steam launch** | Launches with your selected mods or temporarily disables managed mods for a comparison run. |
| **Save backups** | Creates and restores snapshots of local game saves. Automatic backup before launch is optional. |

## Download and setup

1. Download **Red-River-Mod-Controller_v1.4.2.zip** from the GitHub release and extract it to a writable folder outside the game's `Mods` directory.
2. Double-click `Start-Red-River-Mod-Controller.cmd`.
3. The manager checks your Steam libraries and displays the installed mods it recognizes. If the list stays empty, click **Find game**.
4. For manual setup, open Steam, right-click **Incursion: Red River**, and choose **Manage → Browse local files**. In the manager, click **Browse** and select the folder Steam opened or its `Test_C` subfolder.

The launcher uses Windows PowerShell with an execution policy override limited to that process. It requires no administrator access when the game and manager folders are writable. UE4SS is required to run UE4SS mods.

## Manage and test mods

Close the game before applying changes. Check the mods you want and click **Apply changes**. For a single-mod test, select its row, click **Test selected only**, and apply. **Restore previous** loads the selection from before your last Apply. Click **Apply changes** again to put it back.

For UE4SS scripts, the manager switches between `enabled.txt` and `disabled.txt`. Recognized mod PAKs are shown separately and switch between `.pak` and `.pak.disabled`. The files stay in place. The package scan covers recognized `_P.pak` mod files in `Content/Paks` and `Content/Paks/~mods`, excluding stock Windows packages.

**Save profile** records the current checkboxes under a name. **Load profile** brings those checkboxes back. Click **Apply changes** or **Launch with mods** to use the selection. Mod settings are saved separately from profiles.

## Edit and refresh settings

Click the **mod name** to open its settings panel. Use **Find setting** to narrow the list and **Save settings** to write your edits while the game is closed. For an existing settings file, the manager keeps the last pre-edit copy beside it as `.manager.bak`.

This release has editors for Advanced Radar, BodyPanel, IRRLooted?, IRR Body Locator, IRR Stance HUD, IRR Performance Monitor, IRR Personality, IRR Raid AI Probe, Keep Starting Kit on Death, Mag Check Fire Mode, Post-Raid Damage Log, RaidSkills, Safehouse Overhaul, Unsafe Safes, and Wounder. The fields available depend on the installed version and the settings it exposes in a recognized configuration file or block.

After you install, remove, or change a mod outside the manager, it refreshes the list automatically. An open settings panel also refreshes when its file changes on disk. Automatic refresh waits while you have pending edits. **Reload** reads the files immediately and discards pending checkbox changes. Download and install mod updates separately.

**IRR Raid AI Config** is configured in a live raid. Use **Ctrl+Shift+G** in-game to adjust it.

## Launch through Steam

- **Launch with mods** applies your checked selection and opens the game through Steam.
- **Launch without mods** temporarily disables the scripts and packages managed by the app. Leave the manager open and it restores your previous selection when the game exits. If Steam never starts the game, cancel the Steam launch and use **Restore mods**. If you close the manager first, reopen it after the game is closed to recover your selection.

The no-mods launch is for the entries the manager controls. If it detects an active UE4SS `mods.txt` load list or additional configured mod directories, it blocks that launch. Set custom UE4SS load order separately. Unreal handles PAK priority.

## Back up and restore saves

Open **Save backups** and click **Back up now** with the game closed. The manager copies the current Windows user's local `Test_C/Saved/SaveGames` folder into `%LOCALAPPDATA%/IRRModManager/SaveBackups`. Use **Open backup folder** to find the snapshots.

Turn on **Back up saves before launching from this manager** to back up before either launch option. The preference is off by default. A first launch can proceed before a save folder exists.

To restore, close the game, select a snapshot, click **Restore selected**, and confirm. Restoring replaces the active save folder with that snapshot. The manager preserves the current folder as a separate **before-restore** backup. Snapshots include mod data stored inside `SaveGames`. Keep separate copies of mod data stored elsewhere.

## Report a problem

Include the manager version, what you clicked, the exact error, and whether the game was open. For Steam detection issues, say whether the game is on a separate Steam library drive and whether **Browse** worked. For a launch or restore issue, mention whether the manager stayed open. Please leave save files out of public reports.
