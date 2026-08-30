# SN2MS_REBORN

Reborn Subnautica 2 Mod Settings hub (UE4SS) with a **smoked-glass PDA** UI.

- GitHub: [whagan1310-droid/SN2MS_REBORN](https://github.com/whagan1310-droid/SN2MS_REBORN)
- **No vanilla Settings injection** — full custom overlay (default **F7**, or console `sn2ms`)

## Install

1. Install [UE4SS for Subnautica 2](https://www.nexusmods.com/subnautica2/mods/36).
2. Copy the `SN2MS_REBORN` folder into:
   `Subnautica2\Binaries\Win64\ue4ss\Mods\`
3. Ensure `enabled.txt` exists.
4. **Disable** standalone `CheatToggles` if present (built-in cheats conflict with it).

## Mods tab layout

1. **Cheat Toggles** (top)
2. **Registered mods** (toggles / sliders / rotators from other mods)

### Built-in cheats

- Third Person  
- God Mode  
- Unlimited Oxygen  
- No Hunger  
- No Thirst  
- NoClip  
- Fly  
- Invisible  
- Hide Scuba Mask  
- No Build/Craft Cost  
- Fast Build  
- Unlock All Recipes  
- Unlimited Battery Power  
- Unlimited Base Power  
- Freeze Time Of Day  
- Set Time Of Day (Morning, Afternoon, Night, Midnight)  

Includes **sticky-flag cleanup** and **attribute repair** on load/map transition.

Cheat Toggles (**v1.0.2**) reset all toggle positions to **vanilla** (OFF / first rotator
option) on **game exit** and again on **startup**, so the next save load does not re-arm
leftovers. Exit only persists toggle state (no Apply during Quit/LoadMap teardown).

Hard save: see `WORKING.txt` (tags `working` / `working-v1.0.2-cheats-vanilla`).

## Compatibility contract

- SharedVariables: `SN2ModSettings/<ModId>/<key>` (unchanged for consumer mods)
- Registrations: `ue4ss/Mods/SN2MS_REBORN/registrations/`
- Saved: `ue4ss/Mods/SN2MS_REBORN/saved/`
- Legacy `SN2ModSettings/registrations|saved` still read when present

## Config

Edit `Scripts/config.lua` for hotkeys / menu side. Restart required.

## Version

2.0.0 REBORN — Cheat Toggles hard save **1.0.2** (vanilla-on-exit)
