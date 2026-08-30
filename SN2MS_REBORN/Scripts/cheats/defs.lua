-- Built-in Cheat Toggles (ported from CheatToggles / SN2 Framework).
-- Titles match SN2MS_REBORN Mods-tab list.
--
-- Vanilla-on-exit / startup: all toggles are forced OFF (rotators -> first option)
-- when the game quits, and again on mod startup, so the next save load does not
-- re-arm leftover cheats. UnlimitedPower / UnlockAllRecipes have no real OFF
-- command — clearing the saved toggle still stops us from re-firing them.
-- resetOnStartup on individual defs is kept for clarity (ThirdPerson / FreezeTime)
-- but startup now resets every cheat key.

local CheatDefs = {
    { key = "ThirdPerson",       tag = "ThirdPerson",        title = "Third Person",              description = "Switches camera to third-person view behind your character.",       mode = "command", resetOnStartup = true },
    { key = "GodMode",           title = "God Mode",                   description = "Makes your character invulnerable to all damage.",                                                  mode = "health" },
    { key = "Oxygen",            title = "Unlimited Oxygen",            description = "Prevents oxygen from depleting while underwater.",                                                 mode = "refill", refillCurrent = "Oxygen", refillMax = "MaxOxygen", survivalBlock = "bBlockOxygenConsumption" },
    { key = "Hunger",            title = "No Hunger",                   description = "Stops hunger from decreasing over time.",                                                          mode = "refill", refillCurrent = "Food", refillMax = "MaxFood", survivalBlock = "bBlockFoodConsumption" },
    { key = "Thirst",            title = "No Thirst",                   description = "Stops thirst from decreasing over time.",                                                          mode = "refill", refillCurrent = "Water", refillMax = "MaxWater", survivalBlock = "bBlockWaterConsumption" },
    { key = "NoClip",            tag = "Cheat.NoClip",       title = "NoClip",                     description = "Pass through walls and terrain freely.",                            mode = "tag" },
    { key = "Fly",               tag = "Cheat.Fly",          title = "Fly",                        description = "Enables free flight movement in any direction.",                    mode = "tag" },
    { key = "Invisible",         title = "Invisible",                   description = "Creatures cannot detect or attack you. Instantly drops aggro.",                                    mode = "perception" },
    { key = "HideMask",          tag = "Cheat.HideMask",     title = "Hide Scuba Mask",            description = "Hides the scuba / oxygen mask from view.",                             mode = "tag" },
    { key = "NoCost",            title = "No Build/Craft Cost",         description = "Build and craft without requiring any resources.",                                                  mode = "config_craft", flag = "bEnableNoCost" },
    { key = "FastBuild",         tag = "FastBuild",          title = "Fast Build",                 description = "Greatly increases construction speed.",                              mode = "value", onValue = "20", offValue = "0" },
    { key = "UnlockAllRecipes",  tag = "UnlockAllRecipes",   title = "Unlock All Recipes",         description = "Unlocks every crafting recipe immediately.",                        mode = "command" },
    { key = "UnlimitedBattery",  title = "Unlimited Battery Power",     description = "Batteries never lose charge.",                                                                     mode = "refill", refillCurrent = "Energy", refillMax = "MaxEnergy", refillAttrSet = "UWEMechanicalAttributeSet" },
    { key = "UnlimitedPower",    tag = "UnlimitedPower",     title = "Unlimited Base Power",       description = "Base power supply is always full.",                                 mode = "command" },
    { key = "FreezeTime",        tag = "FreezeTime",         title = "Freeze Time Of Day",         description = "Locks the day/night cycle at the current time.",                    mode = "command", offTag = "UnFreezeTime", resetOnStartup = true },
    { key = "TimePreset",        title = "Set Time Of Day",             description = "Select a time preset: Morning, Afternoon, Night, or Midnight.",                                 mode = "rotator", options = {"Morning", "Afternoon", "Night", "Midnight"}, commandMap = { Morning = "SetTimeOfDay 6:00", Afternoon = "SetTimeOfDay 12:00", Night = "SetTimeOfDay 20:00", Midnight = "SetTimeOfDay 24:00" } },

    -- Environment / vehicle / movement (ported from CheatTogglesUMG)
    { key = "Fog",               tag = "show Fog",           title = "Toggle Fog",                 description = "Toggles underwater and atmospheric fog on or off.",                 mode = "command", fireOnOff = true },
    { key = "RecallTadpole",     title = "Recall Tadpole",              description = "Teleports Tadpole to your current location. Must be within ~150m.",                       mode = "action" },
    { key = "TeleportToTadpole", title = "Teleport To Tadpole",         description = "Teleports you to your Tadpole's location.",                                                 mode = "action" },
    { key = "TadpoleInvisible",  title = "Tadpole Invisibility",        description = "Creatures cannot detect or attack your Tadpole.",                                           mode = "perception_vehicle" },
    { key = "TadpolePower",      title = "Tadpole Unlimited Power",     description = "Keeps your Tadpole's power cell fully charged.",                                            mode = "refill", refillCurrent = "Energy", refillMax = "MaxEnergy", refillAttrSet = "UWEMechanicalAttributeSet", refillActorClass = "SN2Tadpole" },
    { key = "TadpoleSpeed",      title = "Tadpole Speed",               description = "Adjust the Tadpole's max swim speed.",                                                      mode = "rotator_swim", target = "tadpole", options = {"1.0x", "1.5x", "2.0x", "2.5x", "3.0x", "4.0x", "5.0x", "6.0x", "7.0x"}, valueMap = { ["1.0x"] = 800.0, ["1.5x"] = 1200.0, ["2.0x"] = 1600.0, ["2.5x"] = 2000.0, ["3.0x"] = 2400.0, ["4.0x"] = 3200.0, ["5.0x"] = 4000.0, ["6.0x"] = 4800.0, ["7.0x"] = 5600.0 } },
    { key = "SwimSpeed",         title = "Character Swim Speed",        description = "Adjust your character's swim speed.",                                                       mode = "rotator_swim", target = "player", options = {"1.0x", "1.5x", "2.0x", "2.5x", "3.0x", "4.0x", "5.0x", "6.0x", "7.0x"}, valueMap = { ["1.0x"] = 350.0, ["1.5x"] = 525.0, ["2.0x"] = 700.0, ["2.5x"] = 875.0, ["3.0x"] = 1050.0, ["4.0x"] = 1400.0, ["5.0x"] = 1750.0, ["6.0x"] = 2100.0, ["7.0x"] = 2450.0 } },
}

return CheatDefs
