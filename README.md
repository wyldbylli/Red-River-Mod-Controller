# Red River Mod Controller

**Current version · v1.4.2**

Red River Mod Controller is a standalone Windows utility for **Incursion: Red River**. It helps you switch between your regular mod setup and a clean test setup, edit supported mod settings, and back up your local saves.

## Features

- **Steam detection** finds your game installation and lists the mods the controller recognizes.
- **Mod controls** enable or disable UE4SS scripts and recognized mod PAKs individually or all at once.
- **Test selected only** selects one mod and any matching script or package so you can test it on its own.
- **Named profiles** save mod selections for different setups.
- **Settings editor** lets you configure supported mods before launching. The editor uses the same settings files the mods read.
- **Automatic refresh** picks up changes to installed mods and open settings files. It waits while you have unsaved edits.
- **Steam launch controls** let you launch with your selected mods or temporarily disable managed mods for a comparison run.
- **Save backups** let you back up and restore local game saves, with an optional backup before launch.

## Download and setup

1. Open **Releases**, download `Red-River-Mod-Controller_v1.4.2.zip`, and extract it to a writable folder outside the game’s `Mods` folder.
2. Double-click `Start-Red-River-Mod-Controller.cmd`.
3. The controller looks for the game in your Steam libraries. If it needs help, click **Find game** or **Browse**.
4. To find the folder manually, right-click **Incursion: Red River** in Steam and choose **Manage → Browse local files**. Select the folder Steam opens or its `Test_C` subfolder.

The launcher uses Windows PowerShell. UE4SS is required for UE4SS script mods.

## Enable, disable, and test mods

Close the game, check the mods you want, then click **Apply changes**. Use **Enable all** or **Disable all** to change the whole list. To isolate a mod, click its row and choose **Test selected only**. **Restore previous** loads the selection from before your last Apply. Click **Apply changes** again to put it back.

The controller switches UE4SS scripts between `enabled.txt` and `disabled.txt`. Recognized mod PAKs switch between `.pak` and `.pak.disabled`. Both kinds of files stay in place.

Use **Save profile** to name the current selection. **Load profile** brings those checkboxes back. Profiles store which mods are enabled. Each mod’s settings are saved separately.

## Edit mod settings

Click a mod’s **name** to open its settings panel. Use **Find setting** to narrow the list, and click **Save settings** with the game closed. When it edits an existing file, the controller keeps the previous copy as a `.manager.bak` file.

Supported editors include **Advanced Radar, BodyPanel, IRRLooted?, IRR Body Locator, IRR Stance HUD, RaidSkills, Safehouse Overhaul, and Unsafe Safes**. Available options depend on the installed mod version.

**IRR Raid AI Config** is adjusted live during a raid. Enable it in the controller, then use **Ctrl+Shift+G** in-game to open the AI panel.

The controller refreshes after you install, remove, or change a mod outside the app. **Reload** refreshes immediately. Download and install new mod versions separately.

## Launch through Steam

- **Launch with mods** applies your checked selection and starts the game through Steam.
- **Launch without mods** temporarily disables the entries the controller manages. Leave the controller open and it restores your selection when the game exits. If Steam never starts the game, cancel the launch and click **Restore mods**. If you close the controller first, reopen it after the game exits to recover your selection.

A custom UE4SS load list or additional configured mod folders can block **Launch without mods**. Manage custom load order separately. Unreal handles PAK priority.

## Back up and restore saves

Open **Save backups** and click **Back up now** with the game closed. The controller copies your local `Test_C/Saved/SaveGames` folder. **Open backup folder** shows where those copies are stored.

Turn on **Back up saves before launching from this manager** to take a snapshot before either launch option. This setting is off by default.

To restore a backup, close the game, select a snapshot, click **Restore selected**, and confirm. The controller keeps your current save folder as a separate **before-restore** backup. Mod data stored inside `SaveGames` is included. Keep separate copies of data stored elsewhere.

## Report a problem

Include the controller version, what you clicked, the exact error, and whether the game was open. For a detection issue, mention where Steam installed the game and whether **Browse** worked. For a restore issue, say whether the controller stayed open when you exited the game. Please leave save files out of public reports.
