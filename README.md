# Making Hades Accessible

**Note: This project is no longer being actively developed. The source code is available for anyone who wishes to continue the work.**

This guide will show you how to install and use the Hades accessibility mods.

Note: This guide assumes that you have Hades already installed. If you need help with Hades's installation, your search engine of choice is the answer.

Extra note: This guide will focus on the Steam build because it's the most used client among the blind. The mods should also work with the game from other PC stores, such as the Epic Games Store, but they are tested on Steam. The installer only finds Steam copies by itself, so for any other store, browse to your game folder.

## Requirements

- An official copy of Hades
- Windows 10 or newer
- Your preferred screen reader

## Installing the Mods

### Using the Installer

Download the installer [here](https://github.com/MichaelJohann1/hades-accessibility-mods-installer/releases/latest/download/HadesAccessibilityInstaller.exe). Run the installer. It will ask you to browse for your game directory. If it already has your game directory shown, just tab to Install and press Enter. If your game has no x64 folder, the installer puts the files next to Hades.exe in the folder you chose. There are also 2 checkboxes for the readme and changelog if you'd like to save them to the folder the installer is in. Once the mods are installed, an Open Debug Log Folder button will be available to open the folder containing debug log files. There are also View License and View Original License buttons to view the license files.

The installer source code is available in a [separate repository](https://github.com/MichaelJohann1/hades-accessibility-mods-installer).

### Removing Old Mods

Old versions of these accessibility mods were a set of folders in the game's Content\Mods folder. They are now built into xinput1_4.dll. If the old ones are still there, they run twice and cause problems, such as mod menus not opening.

The installer (version 1.13 and newer) finds the old accessibility mods and removes only those. It also takes the lines that load them out of the game's scripts. Mods from other people in Content\Mods stay, and so do ModUtil and modimporter.py if you have other mods. If you have no other mods, the installer removes ModUtil and modimporter.py along with our old files.

Installer versions before 1.13 delete the whole Mods folder. If you use other mods, get the newest installer first.

If you are installing manually, delete these folders from Content\Mods, if you have them:

- Folders whose names start with `Accessible`
- `AccesibilityDoor-MenuVer`, `AccesibilityResourceMenu` and `AccesibilityStoreMenu`
- `GodGaugeSounds`, `NoTrapDamage`, `RelationshipMenu` and `RewardMenu`

Then run modimporter.py again, so the game stops loading them. If you have no other mods, delete the whole Mods folder and modimporter.py after that.

### Using Other Mods

You can use this mod together with other mods for Hades. If another mod adds boons, or gods who give them, the boon menu reads their names, descriptions, values and tooltips. This works when the other mod adds its text to the game's text files, as the game itself needs that to show it. A menu that another mod makes itself is not read.

If a mod uses ModUtil, it needs a current version. With the ModUtil from 2021, the game freezes when you change rooms. The installer (version 1.13 and newer) updates an outdated ModUtil to 2.10.0, the last version for Hades 1. You do not need to run modimporter.py again. The old one is kept in Content\ModUtil-old, and you can delete it once your mods work. If you install by hand, get ModUtil 2.10.0 yourself; versions 3.0 and later are for Hades II.

### Manual Installation

Download the latest mod release [here](https://github.com/MichaelJohann1/hades-accessibility-mods/releases/latest). Copy xinput1_4.dll to your Hades install folder's x64 directory. For example: `C:\Program Files (x86)\Steam\steamapps\common\Hades\x64`. If your game has no x64 folder, copy it next to Hades.exe.

That file is all you need. If you are updating from an older version, you can delete Tolk.dll, nvdaControllerClient64.dll and the `languages` and `subtitles` folders from the same place. The mod no longer uses them.

## Using the Mods

All in-game menus have screen reader support. When you navigate menus, items and descriptions will be spoken automatically by your screen reader.

Voice lines are spoken whenever the game's own Subtitles setting is on, with the speaker's name (e.g. "Achilles: I hope you're well, lad."). This includes end-of-conversation remarks, ambient barks, and other voice lines that play outside of the main dialogue system.

To stop them, turn off Subtitles in the game's Settings menu. The change takes effect on the next line. With Subtitles off, lines that have no recorded voice and dialogue choices are still read. There is no separate mod key for this any more; the backslash key and the right stick click (R3) now turn the attack warning tones on or off.

The text of these lines comes from the game's own subtitle files, so there is nothing extra to install.

The game's own menus, listed below, are read as you navigate. Each menu reads its title when it opens, along with any message it shows. When you close a popup or a submenu, the menu you return to is read again. The text comes from the game, so it is in the game's language.

Toggles announce whether they are on or off when you reach them, and again when you change them. For example: "Subtitles, toggle, on". Sliders announce their value as a percentage. While you move a slider it stays quiet, then speaks the final value once you stop.

If the game has help text for an item, it is read after the item's name. Move to another item to skip it. Help text is available in the Pause, Settings, Display, Controls and Save File Select menus. On the pause menu, Quit and Give Up read your save status, such as how long ago your progress was saved.

On the Save File Select screen, each slot reads everything shown on it, such as your location, escape attempts and when you last played. In the Controls menu, each action reads the key or mouse button it uses, or the controller button if you are using a controller. It reads the new one after you change it. The current resolution, language and save slot are announced as "selected".

Menus covered:

- Main Menu / Title Screen
- Pause Menu
- Settings Menu
- Display Settings
- Controls / Key Bindings
- Save File Select
- Confirmation dialogs (the prompt is read aloud)

## Mod Keystrokes

### Game Controller

Hit the select button on your Xbox controller to get to the following menus:

- D-pad up to check your resources such as health, darkness, etc. Navigate items with D-pad up and down.
- D-pad down to open up the rewards menu to access rewards such as those that pop up after completing a chamber and god boons at the start of a run. You can also use this menu to access infernal troves, wells of Charon, pools of purging, and the curing poison fountains at the Temple of Styx during a chamber run. Note: each item in the rewards menu can be selected by pressing the A button on your controller. You'll be teleported to the item that you've chosen and you can interact with it by pressing the interact button (RB) on your controller.
- D-pad right to access the items in Charon's shop. Note: Press A to teleport to the selected item on the menu and interact with it by using the interact button (RB) on your controller.
- D-pad left to access the doors menu. Note: when a door is selected, you're automatically teleported to it.
- Open the Codex (LB) then press right trigger (RT) to access the relationships menu. Navigate items with D-pad up and down.

You can press B on your controller to exit out of a menu without selecting anything.

While in the House of Hades, hitting the select button instantly brings up the rewards menu, and hitting the special attack button (Y) on the controller brings up the resources menu. These keystrokes are specific only while within the House of Hades.

The rewards menu in the House of Hades now opens in the room you are currently in. Each room includes objects that are only available in that room. In the main hall, the Mirror of Night and a door to the bedroom are available. In the bedroom, the Bed, Orpheus's Lyre, the Scrying Pool, and doors to the main hall and courtyard are available when unlocked. In the admin office, the Run Tracker, Run History, Water Cooler, Office Posters, and a door to the main hall are available. Inspect points are now also included in the rewards menu.

### Keyboard

Press B on your keyboard and the following keys to access the following menus:

- W to check your resources such as health, darkness, etc. Navigate items with W and S.
- S to open up the rewards menu to access rewards such as those that pop up after completing a chamber. You can also use this menu to access god boons at the start of a run, infernal troves, wells of Charon, pools of purging, and the curing poison fountains at the Temple of Styx during a chamber run. Note: each item in the rewards menu can be selected by pressing the spacebar on your keyboard. You'll be teleported to the item that you've chosen and you can interact with it by pressing E.
- D to access the items in Charon's shop. Note: Press the spacebar to teleport to the selected item on the menu and interact with it by pressing E.
- A to access the doors menu. When a door is selected, you're automatically teleported to it.
- Open the Codex (C) then press G to access the relationships menu. Navigate items with W and S.

Note: You can press backspace to exit out of a menu without selecting anything.

While in the House of Hades, hitting the B key on the keyboard instantly brings up the rewards menu, and hitting the special attack key (Q) on the keyboard brings up the resources menu. These keystrokes are specific only while within the House of Hades.

Extra note: JAWS users: Note that JAWS intercepts the escape and backspace keys, so if you need to pause or cancel, either use key pass-through, or use shift-escape and shift-backspace instead.

## Damage Feedback

Press Shift+Backslash (|) on the keyboard or click the left stick (L3) on the controller to cycle through damage feedback modes:

- **Off**: No damage feedback (default).
- **Audible Healthbars**: Plays a synthesized tone when you hit an enemy. The pitch indicates the enemy's remaining health — high pitch means full health, low pitch means near death. A distinct low tone plays on kill. Armor hits have a textured noise sound.
- **Damage Dealt**: Speaks the damage amount (e.g. "50 health", "30 armor", "Killed").
- **Combined**: Both audible healthbars and spoken damage at the same time.

Your damage feedback preference is saved automatically and persists across game sessions.

## Attack Warning Tones

A short tone plays just before an enemy's attack lands, about a third of a second ahead, so you know when to dash. It is always the same distance ahead, however long the enemy winds up. Attacks that mark the ground first and hit later, such as Alecto's lightning, are timed to the hit.

- **Bosses**: a lower, longer rising tone.
- **Other enemies**: a short, high chirp.

The tone comes from the side the enemy is on, and is quieter when the enemy is further away. Dashes, summons and healing make no tone, and neither do traps or charmed enemies.

The tones are on by default. Press Backslash on the keyboard or click the right stick (R3) on the controller to turn them off or on. Your choice is saved.

## Cast Tones

After you throw your Cast, a repeating ping leads you to the ammo (Bloodstone) once it is on the ground. If the Cast sticks in an enemy, the ping starts when the ammo drops out of it.

- **Left or right**: the ping comes from the side the ammo is on.
- **Pitch**: higher when the ammo is up the screen from you, lower when it is down the screen. A middle pitch means it is level with you.
- **Speed and volume**: faster and louder as you get closer.

With several on the ground, the ping leads to the nearest one. When you are close, the game pulls the ammo to you. The ping pauses during dialogue and in menus, and stops when there is nothing left to pick up.

The tones are on by default. Press Ctrl+Backslash on the keyboard to turn them off or on; there is no controller button for this. Your choice is saved.

## Screen Readers and Windows Voices

The mod speaks through the [Prism](https://github.com/ethindp/prism) library, which is built into it. It works with NVDA, JAWS, ZoomText, System Access, Window-Eyes, ZDSR, BoyPCReader, PC-Talker and SenseReader, and also sends the text to your braille display if your screen reader supports that. You can start, close or restart your screen reader while the game is running.

If none of these is running when the game starts, the mod speaks with your default Windows voice instead. As soon as you start a screen reader, the mod uses that. Once it has used a screen reader, it does not go back to the Windows voice, so nothing else starts talking while your screen reader restarts.

To never hear the Windows voice, create a text file named `windows_voice.flag` next to xinput1_4.dll with just the number 0 in it, then restart the game. Delete the file to allow the voice again.

## Passive Mods

There are two mods in the package which do not have keystrokes, as they work in the background:

- NoTrapDamage: Makes Zagreus immune to damage from traps and standing magma. It is near impossible for a blind player to avoid these, so the mod prevents them getting in the way of gameplay.
- GodGaugeSounds: Plays audible cues to indicate the charging status of the god gauge, which is used by Zagreus to evoke a god's aid. As the gauge charges, a ding is played to indicate one charge is available, 2 dings when 2 charges are available, etc., until the entire gauge is full to maximum, at which point a more prominent alert is played.

## Extra Resources

Aaron77 and hllf worked on an excellent Hades video tutorial which you can find [here](https://youtu.be/G05IHIRLAgE).

## Support

If you have bugs that make the game or the mod not playable, or you notice the mod is missing something, please send a log to the Hades support channel on [this Discord server](https://discord.gg/p3PZwVSJVu).

To find your log, go to the logs folder in your x64 folder in your Hades game directory and either copy the latest log or the log that the error was in. Logs are timestamped. Or you can open the installer and press the Open Log Folder button. This will only work if the game has been run at least once.

If you just have a suggestion, you don't need to include a log. Suggestions should also be posted to the Hades support channel, not the Hades general channel.

## Donate

If you liked this project and would like to donate, you can do so [here](https://ko-fi.com/michaeljohann). This project is no longer being developed.

## Translation

### Built-in Translation

The accessibility mods include built-in translation support for 10 languages: German, Spanish, French, Italian, Japanese, Korean, Polish, Portuguese (Brazil), Russian, and Simplified Chinese. The mod automatically detects your game language from Hades' settings and translates all accessibility speech output — including menu names, item descriptions, boon information, and UI labels — into your language.

To use built-in translation, simply set your preferred language in the Hades settings menu. The mod will detect the change and apply translations the next time you start the game. The mod's own text stays in English for languages it has no translation for.

The translations are built into the mod, so there is nothing extra to install.

### NVDA Instant Translate

If your language is not supported by the built-in translation, or if you prefer real-time translation of all speech output, you can use the NVDA Instant Translate addon. This approach supports more languages than Hades ever could.

You can download the addon from the [NVDA Add-ons website](https://addons.nvda-project.org/addons/instantTranslate.en.html) or find it in the NVDA Add-on Store.

To set it up:

1. Open NVDA Preferences, then Settings.
2. Go to the Instant Translate section.
3. Set your source language to English.
4. Set your target language to the language you want to translate to.
5. Hit OK.
6. Press NVDA+Shift+T, then V to enable auto translate.

## Building from Source

The full source code for this project is available on [GitHub](https://github.com/MichaelJohann1/hades-accessibility-mods).

### Prerequisites

- Visual Studio 2022 (Community edition or higher) with the **C++ Desktop Development** workload, or Visual Studio Build Tools with MSVC v143. Also select the **C++ ATL for v143 build tools** component, which the Prism library needs
- Python 3.10+
- Windows 10/11 x64

### Project Structure

```
src/cpp/          C++ DLL source (xinput1_4.dll proxy)
src/lua/          Lua accessibility mods (33 mods)
src/modutil/      ModUtil v2.10.0 (dependency)
vendor/MinHook/   MinHook hooking library
vendor/prism/     Prism speech library (downloaded by the build script)
scripts/          Build and code generation scripts
```

The DLL works by proxying `xinput1_4.dll` — the game loads it thinking it's XInput, and it forwards those calls to the real system DLL while also hooking the game's Lua 5.2 runtime to add screen reader support. Speech goes through [Prism](https://github.com/ethindp/prism), which is linked into the DLL.

All 33 Lua accessibility mods plus ModUtil are embedded directly into the DLL as C++ string literals. There are no external `.lua` files to deploy, just the DLL.

### Build Steps

1. Clone the repository:
   ```
   git clone https://github.com/MichaelJohann1/hades-accessibility-mods.git
   cd hades-accessibility-mods
   ```

2. Generate the translations. If you skip this step, the DLL speaks the mod's own text in English only:
   ```
   python scripts/generate_language_files.py
   ```

3. Generate the embedded mods file. This reads all Lua source files from `src/lua/` and `src/modutil/` and generates `src/cpp/embedded_mods.cpp` containing the Lua source as C++ raw string literals:
   ```
   python scripts/generate_embedded_mods.py
   ```

4. Build the DLL using the included build script. It auto-detects your Visual Studio installation. The first time, it also runs `scripts/get_prism.ps1`, which downloads the Prism speech library (84 MB) and checks it:
   ```
   powershell -ExecutionPolicy Bypass -File scripts/build.ps1
   ```
   Alternatively, run `scripts/get_prism.ps1` once, then open `hades.slnx` in Visual Studio and build the Release x64 configuration.

The built `xinput1_4.dll` will be in the `src/cpp/x64/Release/` directory.

### Deploying After Building

Copy `xinput1_4.dll` from `src/cpp/x64/Release/` to your Hades install folder's `x64/` directory (e.g. `C:\Program Files (x86)\Steam\steamapps\common\Hades\x64\`).

Translations are compiled into the DLL, and game text and voice line text are read from the game's own files, so there is nothing else to copy.

### Other Build Scripts

- **`scripts/generate_embedded_mods.py`** (required before every build) — reads all Lua mod source files and generates `embedded_mods.cpp`, and puts the translations from `languages/` into `embedded_languages.cpp`. You must run this after changing any Lua source or translation before building the DLL, otherwise the DLL will contain stale mod code. This is required for both English and non-English builds.
- **`scripts/generate_language_files.py`** (required for non-English) — checks the translations in `scripts/ui_translations/` and generates `languages/{lang}.lua` for the 10 supported languages. These cover only the mod's own wording; names and descriptions of things in the game are read from the game's files while it runs. After changing a string in `ZLocalizationCore.lua`, update the translation files, run this, then run `generate_embedded_mods.py`.

### Debug Keys

Debug keys are developer tools for spawning boons, items, and triggering game events during testing. They are **disabled by default** in public builds.

To make a debug build, run **`scripts/build-debug.ps1`**. It creates a `chaos.dat` gate file (if one isn't already present) and builds the DLL with `ENABLE_DEBUG_KEYS` defined. Deploy **both** the built `xinput1_4.dll` and `chaos.dat` to the game's `x64/` directory. Debug keys turn on simply when `chaos.dat` is present next to the DLL — there is no hash or content check — and deleting `chaos.dat` turns them off again. (Public release builds are compiled without `ENABLE_DEBUG_KEYS`, so a normal DLL has no debug keys regardless of whether `chaos.dat` is present.)

See [DEBUG_KEYS.md](DEBUG_KEYS.md) for the full list of debug key bindings.

### Using Claude

A `CLAUDE.md` file is included in this repository with detailed architecture documentation, crash history, and codebase conventions. If you use [Claude Code](https://claude.ai/claude-code) for development, it will automatically read this file for context.

## License

This project is licensed under the GNU General Public License v3.0 — see [LICENSE.txt](LICENSE.txt) for details.

The original Lua accessibility mods by hllf (2021) are licensed under the MIT License — see [LICENSE-ORIGINAL.txt](LICENSE-ORIGINAL.txt).

Third-party components (MinHook, ModUtil, Prism and the libraries in it) retain their original licenses — see [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).

## Credits

This mod was made by Michael Johann with help from Claude.

Huge thanks to the original devs hllf and JLove. Without you this could not have been done!

Huge thanks to Hamada for showing that adding Tolk support to the in-game menus of Hades was possible and providing the skeleton for the DLL.

Speech library: [Prism](https://github.com/ethindp/prism) by Ethin Probst and contributors.

NVDA Instant Translate addon: Alexy Sadovoy, Beqa Gozalishvili, Mesar Hameed, Alberto Buffolino and other NVDA contributors.

ReadMe author: Ryok, updated by Michael Johann.
